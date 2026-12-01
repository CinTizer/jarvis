"""Лёгкий Telegram-бот Джарвиса (long polling, без лишних зависимостей).

Отдельный контейнер `jarvis-telegram`. Токен: JARVIS_TELEGRAM_TOKEN.
Отвечает на личные сообщения и в группах (префикс !jarvis / !джарвис, /jarvis)
через основной FastAPI-сервер jarvis-api (qwen2.5:3b + навыки).

**Режим секретаря** (`JARVIS_TELEGRAM_SECRETARY=1`): если владелец не в сети
(явно `/offline`) или долго не отвечает (`JARVIS_TELEGRAM_AWAY_AFTER` секунд),
бот отвечает собеседнику **от его имени**, сообщает, что владелец недоступен,
принимает сообщение/вопрос, отвечает на него силами Джарвиса и **пересылает
копию владельцу** в личку. Владелец управляет: `/online`, `/offline`,
`/secretary on`, `/secretary off`, `/status`.

Владелец: `JARVIS_TELEGRAM_OWNER_ID` (числовой Telegram id). Если не задан —
запоминается первым отправителем личного сообщения боту.
"""

from __future__ import annotations

import asyncio
import json
import os
import time

import httpx

TOKEN = os.getenv("JARVIS_TELEGRAM_TOKEN", "").strip()
JARVIS_API = os.getenv("JARVIS_API_URL", "http://jarvis-api:8000").rstrip("/")
TG_API = f"https://api.telegram.org/bot{TOKEN}"
PREFIXES = ("!jarvis", "!джарвис", "/jarvis", "/джарвис")

SECRETARY = os.getenv("JARVIS_TELEGRAM_SECRETARY", "1").strip().lower() not in {"0", "false", "no", "off"}
AWAY_AFTER = int(os.getenv("JARVIS_TELEGRAM_AWAY_AFTER", "300"))  # сек без сообщений владельца = «долго не отвечает»
OWNER_ID = int(os.getenv("JARVIS_TELEGRAM_OWNER_ID", "0") or 0)
OWNER_NAME = os.getenv("JARVIS_TELEGRAM_OWNER_NAME", "сэр").strip() or "сэр"

# --- лёгкое состояние в памяти (без БД) ---
_state: dict = {
    "secretary": SECRETARY,
    "owner_online": True,        # явно управляется владельцем
    "owner_last_seen": None,     # monotonic время последнего сообщения владельца
    "owner_id": OWNER_ID,
}


def _owner_available() -> bool:
    """Владелец «на связи»? Если не в сети (offline) или давно молчит — нет."""
    if not _state["owner_online"]:
        return False
    last = _state["owner_last_seen"]
    if last is None:
        return False
    return (time.monotonic() - last) < AWAY_AFTER


async def jarvis_reply(client: httpx.AsyncClient, text: str) -> str:
    try:
        response = await client.post(
            f"{JARVIS_API}/api/chat",
            json={"message": text, "history": [], "temperature": 0.6},
            timeout=150,
        )
        response.raise_for_status()
    except Exception as exc:  # noqa: BLE001
        return f"Сэр, ядро недоступно: {exc}"

    answer = ""
    for line in response.text.splitlines():
        line = line.strip()
        if not line.startswith("data:"):
            continue
        try:
            data = json.loads(line[5:])
        except json.JSONDecodeError:
            continue
        if data.get("type") == "done":
            answer = data.get("text", "")
        elif data.get("type") == "error":
            return f"Сэр, ошибка ядра: {data.get('message', '')}"
    return answer.strip() or "Сэр, пустой ответ."


def _wants_answer(text: str, chat_type: str) -> bool:
    if chat_type == "private":
        return True
    lower = text.lower().strip()
    return any(lower.startswith(p) for p in PREFIXES)


def _is_owner(user_id: int) -> bool:
    return bool(_state["owner_id"]) and user_id == _state["owner_id"]


async def _send(client: httpx.AsyncClient, chat_id: int, text: str) -> None:
    try:
        await client.post(f"{TG_API}/sendMessage", json={"chat_id": chat_id, "text": text[:4000]})
    except Exception as exc:  # noqa: BLE001
        print("send error:", exc, flush=True)


async def _notify_owner(client: httpx.AsyncClient, text: str) -> None:
    if _state["owner_id"]:
        await _send(client, _state["owner_id"], text)


async def main() -> None:
    if not TOKEN:
        raise SystemExit("JARVIS_TELEGRAM_TOKEN не задан")
    offset = 0
    async with httpx.AsyncClient(timeout=70) as client:
        me = (await client.get(f"{TG_API}/getMe")).json()
        print("Telegram bot ready as", me.get("result", {}).get("username"),
              "| secretary:", _state["secretary"], "| away_after:", AWAY_AFTER, flush=True)
        while True:
            try:
                r = await client.get(
                    f"{TG_API}/getUpdates",
                    params={"offset": offset, "timeout": 50, "allowed_updates": ["message"]},
                )
                data = r.json()
                for update in data.get("result", []):
                    offset = update["update_id"] + 1
                    message = update.get("message") or {}
                    text = (message.get("text") or "").strip()
                    chat = message.get("chat") or {}
                    chat_id = chat.get("id")
                    user = message.get("from") or {}
                    user_id = user.get("id", 0)
                    if chat_id is None:
                        continue

                    is_owner = _is_owner(user_id) or (
                        chat.get("type") == "private" and not _state["owner_id"]
                    )
                    # первый личный отправитель становится владельцем
                    if chat.get("type") == "private" and not _state["owner_id"] and user_id:
                        _state["owner_id"] = user_id
                        is_owner = True

                    # --- команды управления секретарём (только владелец) ---
                    low = text.lower()
                    if is_owner and low in ("/online", "/я на связи", "/я в сети"):
                        _state["owner_online"] = True
                        _state["owner_last_seen"] = time.monotonic()
                        await _send(client, chat_id, "Хорошо, я отмечу вас на связи.")
                        continue
                    if is_owner and low in ("/offline", "/не в сети", "/я не в сети", "/отошёл", "/отошел"):
                        _state["owner_online"] = False
                        await _send(client, chat_id, "Хорошо, я буду отвечать за вас, пока вы не вернётесь.")
                        continue
                    if is_owner and low.startswith("/secretary"):
                        parts = low.split()
                        on = parts[1] if len(parts) > 1 else "on"
                        _state["secretary"] = on not in ("off", "выкл", "0", "false", "no", "нет")
                        await _send(client, chat_id, "Секретарь включён." if _state["secretary"] else "Секретарь выключен.")
                        continue
                    if is_owner and low == "/status":
                        avail = _owner_available()
                        await _send(client, chat_id, json.dumps({
                            "secretary": _state["secretary"],
                            "owner_online": _state["owner_online"],
                            "owner_available": avail,
                            "owner_id": _state["owner_id"],
                            "away_after_sec": AWAY_AFTER,
                        }, ensure_ascii=False, indent=1))
                        continue

                    # отмечаем активность владельца
                    if is_owner:
                        _state["owner_last_seen"] = time.monotonic()
                        _state["owner_online"] = True

                    if not text:
                        continue
                    if not _wants_answer(text, chat.get("type", "private")):
                        continue

                    for prefix in PREFIXES:
                        if text.lower().startswith(prefix):
                            text = text[len(prefix):].strip(" :\n")
                            break
                    if not text:
                        text = "привет"

                    answer = await jarvis_reply(client, text)

                    # --- режим секретаря ---
                    secretary_active = (
                        _state["secretary"] and not is_owner and not _owner_available()
                    )
                    if secretary_active:
                        intro = (
                            f"{OWNER_NAME} сейчас не в сети. Это Джарвис — секретарь. "
                            f"Я отвечаю от имени {OWNER_NAME}. "
                        )
                        outgoing = intro + answer
                        await _send(client, chat_id, outgoing)
                        # переслать владельцу копию
                        who = user.get("username") or user.get("first_name") or str(user_id)
                        await _notify_owner(
                            client,
                            f"📨 Секретарь ответил за вас пользователю {who} (chat {chat_id}).\n\n"
                            f"Запрос: {text[:500]}\n\nОтвет: {answer[:1500]}",
                        )
                    else:
                        await _send(client, chat_id, answer)
            except Exception as exc:  # noqa: BLE001
                print("telegram loop error:", exc, flush=True)
                await asyncio.sleep(5)


if __name__ == "__main__":
    asyncio.run(main())
