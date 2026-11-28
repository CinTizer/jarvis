"""Серверный синтез речи: Google (быстро), Edge (качественно), Piper (офлайн).

Голос задаётся идентификатором с префиксом движка:
    gtts:ru                   — Google, русский (по умолчанию, ~0,7 с на фразу)
    edge:ru-RU-DmitryNeural   — нейроголос Microsoft (лучшая интонация, медленнее)
    piper:ru_RU-dmitri-medium — локальный Piper (работает без интернета)

Если выбранный сетевой движок недоступен, сервер сам переключается на Piper.
"""

from __future__ import annotations

import asyncio
import io
import os
import threading
import time
import wave
from collections import OrderedDict, deque
from pathlib import Path
from typing import Optional

from fastapi import APIRouter, Header, HTTPException, Request
from fastapi.responses import Response
from pydantic import BaseModel, Field

VOICES_DIR = Path(os.getenv("PIPER_VOICES_DIR", "/voices"))
DEFAULT_VOICE = os.getenv("JARVIS_TTS_VOICE", "gtts:ru")
MAX_CHARS = int(os.getenv("JARVIS_TTS_MAX_CHARS", "1200"))
API_TOKEN = os.getenv("JARVIS_API_TOKEN", "").strip()
EDGE_TIMEOUT = float(os.getenv("JARVIS_TTS_TIMEOUT", "25"))
TTS_CONCURRENCY = int(os.getenv("JARVIS_TTS_CONCURRENCY", "2"))
TTS_RATE_LIMIT = int(os.getenv("JARVIS_RATE_LIMIT_TTS", "60"))

CACHE_MAX_BYTES = 48 * 1024 * 1024
CACHE_MAX_ITEMS = 200

GTT_VOICES = {
    "gtts:ru": ("Google · русский", "ru"),
    "gtts:en": ("Google · English", "en"),
}

EDGE_VOICES = {
    "ru-RU-DmitryNeural": "Дмитрий · нейро",
    "ru-RU-SvetlanaNeural": "Светлана · нейро",
    "ru-RU-DariyaNeural": "Дарья · нейро",
    "en-US-GuyNeural": "Guy · English neural",
}

# Старые идентификаторы Piper продолжают работать — ведут на нейроголос.
PIPER_ALIASES = {
    "ru_RU-dmitri-medium": "ru-RU-DmitryNeural",
    "ru_RU-denis-medium": "ru-RU-DmitryNeural",
    "ru_RU-ruslan-medium": "ru-RU-DmitryNeural",
    "ru_RU-irina-medium": "ru-RU-SvetlanaNeural",
}

PIPER_LABELS = {
    "ru_RU-dmitri-medium": "Дмитрий · Piper (офлайн)",
    "ru_RU-denis-medium": "Денис · Piper (офлайн)",
    "ru_RU-ruslan-medium": "Руслан · Piper (офлайн)",
    "ru_RU-irina-medium": "Ирина · Piper (офлайн)",
}

router = APIRouter(prefix="/api/tts", tags=["tts"])

_voice_cache: dict[str, object] = {}
_cache: OrderedDict[tuple, tuple[bytes, str]] = OrderedDict()
_cache_bytes = 0
_cache_lock = threading.Lock()
_synth_lock = threading.Lock()
_net_sem: Optional[asyncio.Semaphore] = None
_rate_lock = asyncio.Lock()
_rates: dict[str, deque[float]] = {}


class TtsRequest(BaseModel):
    text: str = Field(min_length=1, max_length=MAX_CHARS)
    voice: Optional[str] = None
    rate: float = Field(default=1.0, ge=0.5, le=2.0)


def check_token(token: Optional[str]) -> None:
    if API_TOKEN and token != API_TOKEN:
        raise HTTPException(status_code=401, detail="Неверный API-токен")


async def enforce_rate(request: Request) -> None:
    if TTS_RATE_LIMIT <= 0:
        return
    now = time.monotonic()
    host = request.client.host if request.client else "unknown"
    async with _rate_lock:
        queue = _rates.setdefault(host, deque())
        while queue and now - queue[0] > 60:
            queue.popleft()
        if len(queue) >= TTS_RATE_LIMIT:
            raise HTTPException(429, "Слишком много запросов озвучки.")
        queue.append(now)


def piper_voice_ids() -> list[str]:
    if not VOICES_DIR.exists():
        return []
    return [path.stem for path in sorted(VOICES_DIR.glob("*.onnx"))]


def piper_voices() -> list[dict]:
    return [
        {"id": f"piper:{stem}", "label": PIPER_LABELS.get(stem, stem)}
        for stem in piper_voice_ids()
    ]


def list_voices() -> list[dict]:
    voices = [{"id": key, "label": label} for key, (label, _) in GTT_VOICES.items()]
    voices.extend(
        {"id": f"edge:{voice_id}", "label": label}
        for voice_id, label in EDGE_VOICES.items()
    )
    voices.extend(piper_voices())

    if DEFAULT_VOICE not in {item["id"] for item in voices}:
        voices.insert(0, {"id": DEFAULT_VOICE, "label": DEFAULT_VOICE})
    return voices


def split_voice(name: str) -> tuple[str, str]:
    """Определяет движок и внутреннее имя голоса."""
    if name.startswith("piper:"):
        return "piper", name[len("piper:") :]
    if name.startswith("gtts:"):
        return "gtts", name[len("gtts:") :]
    if name.startswith("edge:"):
        return "edge", name[len("edge:") :]
    if name in EDGE_VOICES:
        return "edge", name
    if name in PIPER_ALIASES:
        return "edge", PIPER_ALIASES[name]
    if name in piper_voice_ids():
        return "piper", name
    if name.startswith("ru"):
        return "gtts", "ru"
    return "gtts", "ru"


def display_voice(name: str) -> str:
    engine, inner = split_voice(name)
    if engine == "gtts":
        return f"gtts:{inner}"
    if engine == "edge":
        return inner
    return inner


def tts_status() -> dict:
    try:
        voices = list_voices()
        return {
            "engine": "hybrid",
            "enabled": bool(voices),
            "default_voice": DEFAULT_VOICE,
            "voices": voices,
        }
    except Exception as exc:  # noqa: BLE001
        return {"engine": "hybrid", "enabled": False, "error": str(exc), "voices": []}


def _cache_get(key: tuple) -> Optional[tuple[bytes, str]]:
    with _cache_lock:
        data = _cache.get(key)
        if data is not None:
            _cache.move_to_end(key)
        return data


def _cache_put(key: tuple, data: tuple[bytes, str]) -> None:
    global _cache_bytes
    with _cache_lock:
        if key in _cache:
            return
        _cache[key] = data
        _cache_bytes += len(data[0])
        while _cache and (
            len(_cache) > CACHE_MAX_ITEMS or _cache_bytes > CACHE_MAX_BYTES
        ):
            _, removed = _cache.popitem(last=False)
            _cache_bytes -= len(removed[0])


def _get_voice(name: str):
    if name not in _voice_cache:
        path = VOICES_DIR / f"{name}.onnx"
        if not path.exists():
            raise HTTPException(status_code=404, detail=f"Голос не найден: {name}")
        try:
            from piper import PiperVoice

            _voice_cache[name] = PiperVoice.load(str(path))
        except Exception as exc:  # noqa: BLE001
            raise HTTPException(
                status_code=503, detail=f"Не удалось загрузить голос: {exc}"
            ) from exc
    return _voice_cache[name]


def synthesize_piper(text: str, voice_name: str, rate: float) -> bytes:
    voice = _get_voice(voice_name)
    from piper import SynthesisConfig

    config = SynthesisConfig(length_scale=1.0 / rate)
    buffer = io.BytesIO()
    with _synth_lock:
        with wave.open(buffer, "wb") as wav_file:
            voice.synthesize_wav(text, wav_file, syn_config=config)
    return buffer.getvalue()


def synthesize_gtts(text: str, lang: str, rate: float) -> bytes:
    from gtts import gTTS

    buffer = io.BytesIO()
    gTTS(text=text, lang=lang or "ru", slow=rate < 0.85).write_to_fp(buffer)
    return buffer.getvalue()


async def synthesize_edge(text: str, voice_name: str, rate: float) -> bytes:
    import edge_tts

    percent = int(round((rate - 1.0) * 100))
    communicate = edge_tts.Communicate(text, voice_name, rate=f"{percent:+d}%")

    async def collect() -> bytes:
        buffer = io.BytesIO()
        async for chunk in communicate.stream():
            if chunk.get("type") == "audio":
                buffer.write(chunk["data"])
        return buffer.getvalue()

    try:
        data = await asyncio.wait_for(collect(), timeout=EDGE_TIMEOUT)
    except asyncio.TimeoutError as exc:
        raise HTTPException(
            status_code=504, detail="Нейроголос не ответил вовремя"
        ) from exc
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(
            status_code=502, detail=f"Нейроголос недоступен: {exc}"
        ) from exc
    if not data:
        raise HTTPException(status_code=502, detail="Нейроголос вернул пустой звук")
    return data


def _fallback_voice(voice_name: str) -> Optional[str]:
    """Подбирает офлайн-голос Piper на случай недоступности сети."""
    available = set(piper_voice_ids())
    if not available:
        return None
    reverse = {edge: piper for piper, edge in PIPER_ALIASES.items()}
    candidate = reverse.get(voice_name)
    if candidate in available:
        return candidate
    for preferred in ("ru_RU-dmitri-medium", "ru_RU-irina-medium"):
        if preferred in available:
            return preferred
    return sorted(available)[0]


async def synthesize(
    text: str, voice_name: str, rate: float
) -> tuple[bytes, str, str]:
    """Возвращает (аудио, mime, фактический движок)."""
    global _net_sem

    engine, inner = split_voice(voice_name)
    key = (engine, inner, round(rate, 2), text)
    cached = _cache_get(key)
    if cached is not None:
        return cached[0], cached[1], "cache"

    if _net_sem is None:
        _net_sem = asyncio.Semaphore(max(1, TTS_CONCURRENCY))

    network_error: Optional[Exception] = None
    if engine == "gtts":
        try:
            async with _net_sem:
                data = await asyncio.wait_for(
                    asyncio.get_running_loop().run_in_executor(
                        None, synthesize_gtts, text, inner, rate
                    ),
                    timeout=EDGE_TIMEOUT,
                )
            result = (data, "audio/mpeg", "gtts")
            _cache_put(key, (data, "audio/mpeg"))
            return result
        except Exception as exc:  # noqa: BLE001
            network_error = exc
            print(f"TTS: Google недоступен ({exc}), пробую Edge", flush=True)

    if engine in ("edge", "gtts") and inner in EDGE_VOICES:
        try:
            async with _net_sem:
                data = await synthesize_edge(text, inner, rate)
            result = (data, "audio/mpeg", "edge")
            _cache_put(key, (data, "audio/mpeg"))
            return result
        except Exception as exc:  # noqa: BLE001
            network_error = exc
            print(f"TTS: Edge недоступен ({exc}), резерв Piper", flush=True)

    fallback = (
        inner if engine == "piper" and inner in piper_voice_ids() else _fallback_voice(inner)
    )
    if fallback is None:
        detail = f": {network_error}" if network_error else ""
        raise HTTPException(status_code=503, detail=f"Нет доступных голосов{detail}")

    data = await asyncio.get_running_loop().run_in_executor(
        None, synthesize_piper, text, fallback, rate
    )
    result = (data, "audio/wav", "piper")
    _cache_put(key, (data, "audio/wav"))
    return result


def preload() -> None:
    """Загружает офлайн-голос при старте, чтобы резерв срабатывал мгновенно."""
    target = _fallback_voice(DEFAULT_VOICE)
    if not target:
        return
    try:
        _get_voice(target)
        print(f"TTS: готов, офлайн-резерв {target} загружен", flush=True)
    except Exception as exc:  # noqa: BLE001
        print(f"TTS: не удалось загрузить {target}: {exc}", flush=True)


@router.get("/voices")
async def voices(x_api_key: Optional[str] = Header(default=None)) -> dict:
    check_token(x_api_key)
    return {"voices": list_voices(), "default": DEFAULT_VOICE, "engine": "hybrid"}


@router.post("")
async def tts(
    request: TtsRequest,
    http_request: Request,
    x_api_key: Optional[str] = Header(default=None),
) -> Response:
    check_token(x_api_key)
    await enforce_rate(http_request)

    voice_name = request.voice or DEFAULT_VOICE
    text = request.text.strip()
    if not text:
        raise HTTPException(status_code=400, detail="Пустой текст")

    data, mime, engine = await synthesize(text, voice_name, request.rate)
    return Response(
        content=data,
        media_type=mime,
        headers={
            "Cache-Control": "private, max-age=300",
            "X-TTS-Voice": display_voice(voice_name),
            "X-TTS-Engine": engine,
        },
    )
