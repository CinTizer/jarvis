"""Discord: чтение каналов и отправка сообщений через бота.

Токен бота хранится только на ПК. Бот должен быть добавлен на сервер
с правом читать историю и отправлять сообщения.
"""

from __future__ import annotations

import re

from . import common

NAME = "discord"
TITLE = "Discord"
DESCRIPTION = "Серверы, каналы и последние сообщения через бота Discord."

TOKEN = common.env("JARVIS_DISCORD_TOKEN")
USER_ID = common.env("JARVIS_DISCORD_USER_ID")
API = "https://discord.com/api/v10"

KEYWORDS = ("дискорд", "discord")


def is_configured() -> bool:
    return bool(TOKEN)


def matches(message: str) -> bool:
    return any(word in message.lower() for word in KEYWORDS)


def _not_configured() -> str:
    return (
        "Сэр, Discord ещё не подключён. Нужен токен бота в файле .env на ПК. "
        "Создайте приложение на discord.com/developers, добавьте бота на "
        "сервер и пришлите токен — дальше я всё настрою сам."
    )


def _headers() -> dict[str, str]:
    return {"Authorization": f"Bot {TOKEN}"}


def _guilds(client) -> list[dict]:
    response = client.get(f"{API}/users/@me/guilds", headers=_headers())
    response.raise_for_status()
    return response.json()


def _channels(client, guild_id: str) -> list[dict]:
    response = client.get(
        f"{API}/guilds/{guild_id}/channels", headers=_headers()
    )
    response.raise_for_status()
    return [channel for channel in response.json() if channel.get("type") == 0]


def _find_channel(client, name: str) -> tuple[str, str] | None:
    needle = name.lower().lstrip("#")
    for guild in _guilds(client):
        for channel in _channels(client, guild["id"]):
            if channel["name"].lower() == needle:
                return channel["id"], f"#{channel['name']} на «{guild['name']}»"
    return None


def _send(client, channel_id: str, text: str) -> None:
    response = client.post(
        f"{API}/channels/{channel_id}/messages",
        headers=_headers(),
        json={"content": text[:1900]},
    )
    response.raise_for_status()


def _dm_channel(client) -> str | None:
    if not USER_ID:
        return None
    response = client.post(
        f"{API}/users/@me/channels",
        headers=_headers(),
        json={"recipient_id": USER_ID},
    )
    response.raise_for_status()
    return response.json().get("id")


def handle(message: str) -> str:
    if not is_configured():
        return _not_configured()

    lower = message.lower()
    with common.http() as client:
        if any(word in lower for word in ("отправь", "напиши", "скажи")):
            if not common.enabled("JARVIS_DISCORD_ALLOW_SEND"):
                return (
                    "Сэр, отправка сообщений в Discord отключена настройкой "
                    "безопасности. Разрешите её в .env, когда будете готовы."
                )
            if "подтверждаю" not in lower:
                return (
                    "Сэр, для отправки в Discord повторите команду со словом "
                    "«подтверждаю». Это защита от случайных сообщений."
                )

            match = re.search(r"#([\w-]{1,100})", message)
            if match:
                found = _find_channel(client, match.group(1))
                if not found:
                    return f"Сэр, канал #{match.group(1)} не найден."
                channel_id, label = found
            else:
                channel_id = _dm_channel(client)
                if not channel_id:
                    return "Сэр, укажите канал в формате #название-канала."
                label = "личные сообщения"

            text = re.sub(r"#[\w-]{1,100}", "", message)
            text = re.sub(
                r"\b(подтверждаю|отправь|напиши|скажи|мне|в|дискорд|discord)\b",
                "",
                text,
                flags=re.IGNORECASE,
            ).strip(" ,.:")
            if not text:
                return "Сэр, что именно отправить?"
            _send(client, channel_id, text)
            return f"Сообщение отправлено в {label}, сэр."

        guilds = _guilds(client)
        if not guilds:
            return "Сэр, бот пока не добавлен ни на один сервер."
        names = ", ".join(guild["name"] for guild in guilds)
        return f"Бот подключён к серверам: {names}. Уточните канал, если нужно прочитать переписку."
