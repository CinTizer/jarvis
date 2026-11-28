"""Автономный Discord-бот Джарвиса.

Отдельный контейнер `jarvis-discord`. Слушает Discord, отвечает на
личные сообщения и упоминания (@J.A.R.V.I.S.), используя основной
FastAPI-сервер `jarvis-api` (модель qwen2.5:3b + навыки).

Токен бота приходит из .env: JARVIS_DISCORD_TOKEN.
Для чтения обычных сообщений включите в Discord Developer Portal
намерение «Message Content Intent» у бота.
"""

from __future__ import annotations

import asyncio
import json
import os

import discord
import httpx

TOKEN = os.getenv("JARVIS_DISCORD_TOKEN", "").strip()
JARVIS_API = os.getenv("JARVIS_API_URL", "http://jarvis-api:8000").rstrip("/")
PREFIXES = ("!jarvis", "!джарвис", "/jarvis", "/джарвис")
MAX_REPLY = 1900

SYSTEM_TRIGGER_STRIP = ("<@", ">")


def _clean(text: str) -> str:
    text = text.strip()
    for prefix in PREFIXES:
        if text.lower().startswith(prefix):
            return text[len(prefix):].strip(" :\n")
    return text


async def jarvis_reply(message: str, history: list[dict]) -> str:
    """Отправляет текст в jarvis-api и возвращает итоговый ответ."""
    async with httpx.AsyncClient(timeout=150) as client:
        try:
            response = await client.post(
                f"{JARVIS_API}/api/chat",
                json={"message": message, "history": history, "temperature": 0.6},
            )
            response.raise_for_status()
        except Exception as exc:  # noqa: BLE001
            return f"Сэр, ядро недоступно: {exc}"

    full = response.text
    answer = ""
    for line in full.splitlines():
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


class JarvisDiscord(discord.Client):
    def __init__(self) -> None:
        intents = discord.Intents.default()
        intents.message_content = True
        super().__init__(intents=intents)

    async def on_ready(self) -> None:
        print(f"Discord bot ready as {self.user}", flush=True)

    async def on_message(self, message: discord.Message) -> None:
        if message.author.bot:
            return

        is_dm = message.guild is None
        mentioned = self.user in message.mentions if self.user else False
        lower = message.content.lower()
        prefixed = any(lower.startswith(p) for p in PREFIXES)

        if not (is_dm or mentioned or prefixed):
            return

        text = message.content
        if self.user:
            text = text.replace(f"<@{self.user.id}>", "").replace(f"<@!{self.user.id}>", "")
        text = _clean(text)
        if not text:
            await message.reply("Сэр, что именно спросить?")
            return

        async with message.channel.typing():
            answer = await jarvis_reply(text, [])

        for chunk in [answer[i:i + MAX_REPLY] for i in range(0, len(answer), MAX_REPLY)] or ["Сэр, пустой ответ."]:
            await message.reply(chunk)


def main() -> None:
    if not TOKEN:
        raise SystemExit("JARVIS_DISCORD_TOKEN не задан")
    client = JarvisDiscord()
    client.run(TOKEN)


if __name__ == "__main__":
    main()
