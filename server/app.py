"""
J.A.R.V.I.S. — HTTP-шлюз к Ollama для мобильного клиента.

Эндпоинты:
    GET  /api/health   — состояние сервера и ядра
    GET  /api/models   — список моделей Ollama
    POST /api/chat     — стриминговый чат (Server-Sent Events)

Формат SSE:
    data: {"type": "delta", "text": "..."}   — очередной кусок ответа
    data: {"type": "done",  "text": "..."}   — готовый ответ целиком
    data: {"type": "error", "message": "..."} — ошибка
"""

from __future__ import annotations

import asyncio
import json
import os
import threading
import time
from collections import deque
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Literal, Optional

import httpx
from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, StreamingResponse
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from tts import preload
from tts import router as tts_router
from tts import tts_status
from skills import status as skills_status
from skills import try_handle as try_skill

OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434").rstrip("/")
DEFAULT_MODEL = os.getenv("JARVIS_MODEL", "qwen2.5:3b")
DEFAULT_TEMPERATURE = float(os.getenv("JARVIS_TEMPERATURE", "0.7"))
API_TOKEN = os.getenv("JARVIS_API_TOKEN", "").strip()
REQUEST_TIMEOUT = float(os.getenv("JARVIS_TIMEOUT", "180"))
APK_PATH = Path(os.getenv("JARVIS_APK_PATH", "/release/JarvisMobile.apk"))
VERSION_PATH = Path(os.getenv("JARVIS_VERSION_PATH", "/release/version.json"))
SKILLS_ENABLED = os.getenv("JARVIS_SKILLS", "1").lower() not in {"0", "false", "no"}

# --- Ограничения нагрузки ---------------------------------------------------
MAX_CONCURRENT_CHATS = int(os.getenv("JARVIS_MAX_CONCURRENT_CHATS", "1"))
CHAT_QUEUE_WAIT = float(os.getenv("JARVIS_CHAT_QUEUE_WAIT", "8"))
MAX_OUTPUT_TOKENS = int(os.getenv("JARVIS_MAX_OUTPUT_TOKENS", "320"))
NUM_CTX = int(os.getenv("JARVIS_NUM_CTX", "4096"))
HISTORY_LIMIT = int(os.getenv("JARVIS_HISTORY_LIMIT", "16"))
NUM_THREAD = int(os.getenv("JARVIS_NUM_THREAD", "8"))
RATE_LIMIT_CHAT = int(os.getenv("JARVIS_RATE_LIMIT_CHAT", "20"))
RATE_WINDOW = float(os.getenv("JARVIS_RATE_WINDOW", "60"))

_chat_sem = asyncio.Semaphore(max(1, MAX_CONCURRENT_CHATS))
_rate_lock = asyncio.Lock()
_rates: dict[str, deque[float]] = {}

SYSTEM_PROMPT = os.getenv(
    "JARVIS_SYSTEM_PROMPT",
    "Ты — Д.Ж.А.Р.В.И.С. (J.A.R.V.I.S.), высокоинтеллектуальный ИИ-ассистент. "
    "Отвечай на русском языке. Твой стиль: вежливый, точный, сдержанный, "
    "с легкой долей сухого британского юмора. Обращайся к пользователю «сэр». "
    "Избегай воды и лишних вступлений, переходи сразу к сути. "
    "Твой ответ будет озвучен голосом, поэтому не используй разметку, "
    "звёздочки, списки и эмодзи — говори обычными предложениями.",
)

@asynccontextmanager
async def lifespan(_: FastAPI):
    threading.Thread(target=preload, daemon=True).start()
    yield


app = FastAPI(
    title="J.A.R.V.I.S. Mobile API",
    version="1.2.0",
    lifespan=lifespan,
)

app.include_router(tts_router)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


class Message(BaseModel):
    role: Literal["user", "assistant", "system"]
    content: str


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=4000)
    history: list[Message] = Field(default_factory=list, max_length=50)
    temperature: float = Field(default=DEFAULT_TEMPERATURE, ge=0.0, le=2.0)
    model: Optional[str] = None


def check_token(token: Optional[str]) -> None:
    if API_TOKEN and token != API_TOKEN:
        raise HTTPException(status_code=401, detail="Неверный API-токен")


async def enforce_rate(request: Request, bucket: str, limit: int) -> None:
    """Простой лимит запросов на IP, чтобы телефон не мог загрузить сервер."""
    if limit <= 0:
        return
    now = time.monotonic()
    host = request.client.host if request.client else "unknown"
    key = f"{bucket}:{host}"
    async with _rate_lock:
        queue = _rates.setdefault(key, deque())
        while queue and now - queue[0] > RATE_WINDOW:
            queue.popleft()
        if len(queue) >= limit:
            raise HTTPException(
                status_code=429,
                detail="Слишком много запросов. Подождите минуту, сэр.",
            )
        queue.append(now)


def build_messages(req: ChatRequest) -> list[dict]:
    messages: list[dict] = [{"role": "system", "content": SYSTEM_PROMPT}]
    recent = [
        item
        for item in req.history
        if item.role in ("user", "assistant") and item.content.strip()
    ][-HISTORY_LIMIT:]
    for item in recent:
        messages.append({"role": item.role, "content": item.content})
    messages.append({"role": "user", "content": req.message})
    return messages


def sse(payload: dict) -> str:
    return f"data: {json.dumps(payload, ensure_ascii=False)}\n\n"


@app.get("/api/health")
async def health() -> dict:
    ok = False
    models: list[str] = []
    error: Optional[str] = None
    try:
        async with httpx.AsyncClient(timeout=5) as client:
            r = await client.get(f"{OLLAMA_URL}/api/tags")
            r.raise_for_status()
            models = [m.get("name", "") for m in r.json().get("models", [])]
            ok = True
    except Exception as exc:  # noqa: BLE001
        error = str(exc)

    return {
        "status": "ok" if ok else "degraded",
        "ollama_url": OLLAMA_URL,
        "ollama": ok,
        "model": DEFAULT_MODEL,
        "model_present": DEFAULT_MODEL in models,
        "models": models,
        "tts": tts_status(),
        "limits": {
            "max_concurrent_chats": MAX_CONCURRENT_CHATS,
            "max_output_tokens": MAX_OUTPUT_TOKENS,
            "num_ctx": NUM_CTX,
            "history_limit": HISTORY_LIMIT,
            "chat_requests_per_minute": RATE_LIMIT_CHAT,
        },
        "error": error,
    }


@app.get("/api/models")
async def models(x_api_key: Optional[str] = Header(default=None)) -> dict:
    check_token(x_api_key)
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            r = await client.get(f"{OLLAMA_URL}/api/tags")
            r.raise_for_status()
            return {"models": [m.get("name", "") for m in r.json().get("models", [])]}
    except Exception as exc:  # noqa: BLE001
        raise HTTPException(status_code=502, detail=f"Ядро недоступно: {exc}") from exc


@app.post("/api/chat")
async def chat(
    req: ChatRequest,
    request: Request,
    x_api_key: Optional[str] = Header(default=None),
) -> StreamingResponse:
    check_token(x_api_key)
    await enforce_rate(request, "chat", RATE_LIMIT_CHAT)

    skill_answer = None
    if SKILLS_ENABLED:
        skill_answer = await run_in_threadpool(try_skill, req.message)

    if skill_answer is not None:
        text = skill_answer.text

        async def skill_stream():
            yield sse({"type": "delta", "text": text})
            yield sse({"type": "done", "text": text})

        return StreamingResponse(
            skill_stream(),
            media_type="text/event-stream",
            headers={
                "Cache-Control": "no-cache",
                "X-Jarvis-Skill": skill_answer.source,
            },
        )

    # Не больше одного одновременного ответа: 3B-модель на CPU иначе захлёбывается.
    try:
        await asyncio.wait_for(_chat_sem.acquire(), timeout=CHAT_QUEUE_WAIT)
    except asyncio.TimeoutError:
        raise HTTPException(
            status_code=429,
            detail="Джарвис занят другим ответом. Попробуйте через несколько секунд.",
        )

    payload = {
        "model": req.model or DEFAULT_MODEL,
        "messages": build_messages(req),
        "stream": True,
        "keep_alive": os.getenv("JARVIS_KEEP_ALIVE", "10m"),
        "options": {
            "temperature": req.temperature,
            "num_ctx": NUM_CTX,
            "num_predict": MAX_OUTPUT_TOKENS,
            "num_thread": NUM_THREAD,
        },
    }

    async def stream():
        full = ""
        try:
            async with httpx.AsyncClient(timeout=REQUEST_TIMEOUT) as client:
                async with client.stream(
                    "POST", f"{OLLAMA_URL}/api/chat", json=payload
                ) as resp:
                    if resp.status_code != 200:
                        body = (await resp.aread()).decode("utf-8", "replace")
                        yield sse(
                            {
                                "type": "error",
                                "message": f"Ядро вернуло {resp.status_code}: {body[:500]}",
                            }
                        )
                        return

                    async for line in resp.aiter_lines():
                        if await request.is_disconnected():
                            return
                        if not line.strip():
                            continue
                        try:
                            chunk = json.loads(line)
                        except json.JSONDecodeError:
                            continue

                        if chunk.get("error"):
                            yield sse({"type": "error", "message": chunk["error"]})
                            return

                        piece = chunk.get("message", {}).get("content", "")
                        if piece:
                            full += piece
                            yield sse({"type": "delta", "text": piece})

                        if chunk.get("done"):
                            break

            yield sse({"type": "done", "text": full})
        except httpx.TimeoutException:
            yield sse({"type": "error", "message": "Ядро не ответило вовремя."})
        except httpx.RequestError as exc:
            yield sse({"type": "error", "message": f"Ошибка связи с ядром: {exc}"})
        except Exception as exc:  # noqa: BLE001
            yield sse({"type": "error", "message": f"Непредвиденная ошибка: {exc}"})
        finally:
            _chat_sem.release()

    return StreamingResponse(
        stream(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
            "Connection": "keep-alive",
        },
    )


@app.get("/api/version")
async def app_version() -> dict:
    """Версия APK для автопоиска обновлений в приложении."""
    if VERSION_PATH.is_file():
        try:
            return json.loads(VERSION_PATH.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            pass
    return {
        "versionName": "1.2.0",
        "versionCode": 3,
        "url": "/apk",
        "notes": "",
    }


@app.get("/api/skills")
async def skills(
    x_api_key: Optional[str] = Header(default=None),
) -> dict:
    check_token(x_api_key)
    return {"enabled": SKILLS_ENABLED, "skills": skills_status()}


@app.get("/")
async def root() -> dict:
    return {
        "name": "J.A.R.V.I.S. Mobile API",
        "version": "1.2.0",
        "docs": "/docs",
        "health": "/api/health",
        "tts": "/api/tts",
        "skills": "/api/skills",
        "apk": "/apk",
    }


@app.get("/apk", response_class=FileResponse)
async def download_apk() -> FileResponse:
    """Отдаёт последнюю сборку Android-клиента прямо в браузер телефона."""
    path = APK_PATH
    if not path.is_file():
        raise HTTPException(status_code=404, detail="APK ещё не собран")
    return FileResponse(
        path,
        media_type="application/vnd.android.package-archive",
        filename=path.name,
    )
