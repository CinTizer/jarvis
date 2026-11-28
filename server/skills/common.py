"""Общие помощники для навыков."""

from __future__ import annotations

import os
import re
from datetime import datetime, timedelta
from typing import Optional

import httpx

USER_AGENT = "JarvisMobile/1.1 (+local)"
HTTP_TIMEOUT = 20.0


def env(name: str, default: str = "") -> str:
    return os.getenv(name, default).strip()


def enabled(name: str) -> bool:
    return env(name).lower() in {"1", "true", "yes", "on"}


def clean_reply(text: str) -> str:
    """Убирает разметку, чтобы ответ нормально звучал."""
    return re.sub(r"\s+", " ", text.replace("**", "")).strip()


def http(auth: tuple[str, str] | None = None) -> httpx.Client:
    return httpx.Client(
        timeout=HTTP_TIMEOUT,
        headers={"User-Agent": USER_AGENT},
        auth=auth,
        follow_redirects=True,
    )


def parse_when(text: str) -> Optional[datetime]:
    """Понимает «сегодня», «завтра», «послезавтра» и время ЧЧ:ММ."""
    now = datetime.now()
    base = now
    lower = text.lower()
    if "послезавтра" in lower:
        base = now + timedelta(days=2)
    elif "завтра" in lower:
        base = now + timedelta(days=1)

    match = re.search(r"\b(\d{1,2})[:.](\d{2})\b", text)
    hour, minute = (int(match.group(1)), int(match.group(2))) if match else (9, 0)
    return base.replace(hour=hour, minute=minute, second=0, microsecond=0)
