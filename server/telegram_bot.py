"""Лёгкий Telegram-бот Джарвиса (long polling, без лишних зависимостей).

Отдельный контейнер `jarvis-telegram`. Токен: JARVIS_TELEGRAM_TOKEN.
Отвечает на личные сообщения и в группах (префикс !jarvis или упоминание
имени при пересылке) через основной FastAPI-сервер jarvis-api.
"""

from __future__ import annotations

import asyncio
import json
import os

import httpx

TOKEN = os.getenv("JARVIS_TELEGRAM_TOKEN", "").strip()
JARVIS_API = os.getenv("JARVIS_API_URL", "http://jarvis-api:8000").rstrip("/")
TG_API = f"https://api.telegram.org/bot{TOKEN}"
PREFIXES = ("!jarvis", "!джарвис", "/jarvis", "/джарвис")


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


async def main() -> None:
    if not TOKEN:
        raise SystemExit("JARVIS_TELEGRAM_TOKEN не задан")
    offset = 0
    async with httpx.AsyncClient(timeout=70) as client:
        me = (await client.get(f"{TG_API}/getMe")).json()
        print("Telegram bot ready as", me.get("result", {}).get("username"), flush=True)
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
                    if not text or chat_id is None:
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
                    await client.post(
                        f"{TG_API}/sendMessage",
                        json={"chat_id": chat_id, "text": answer[:4000]},
                    )
            except Exception as exc:  # noqa: BLE001
                print("telegram loop error:", exc, flush=True)
                await asyncio.sleep(5)


if __name__ == "__main__":
    asyncio.run(main())
