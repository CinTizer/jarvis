"""Слой навыков Джарвиса.

Каждый навык умеет распознать свой запрос по ключевым словам и выполнить
действие на сервере. Токены и доступы живут только здесь, в контейнере,
и никогда не передаются в мобильное приложение.
"""

from __future__ import annotations

import os
from datetime import datetime
from typing import Optional
from zoneinfo import ZoneInfo

from skills import calendar_skill, discord_skill, email_skill, notes, weather

TZ = ZoneInfo(os.getenv("JARVIS_TZ", "Asia/Krasnoyarsk"))

# Порядок важен: более специфичные навыки проверяются раньше.
SKILLS = [
    weather,
    notes,
    email_skill,
    calendar_skill,
    discord_skill,
]


class SkillAnswer:
    def __init__(self, text: str, source: str, used_llm: bool = False) -> None:
        self.text = text
        self.source = source
        self.used_llm = used_llm


def _time_answer(message: str) -> Optional[str]:
    text = message.lower()
    now = datetime.now(TZ)
    months = [
        "января", "февраля", "марта", "апреля", "мая", "июня",
        "июля", "августа", "сентября", "октября", "ноября", "декабря",
    ]
    weekdays = [
        "понедельник", "вторник", "среда", "четверг",
        "пятница", "суббота", "воскресенье",
    ]
    date_text = (
        f"{now.day} {months[now.month - 1]} {now.year} года, "
        f"{weekdays[now.weekday()]}"
    )
    if "который час" in text or "сколько времени" in text:
        return f"Сейчас {now.strftime('%H:%M')}, сэр. {date_text}."
    if "какое сегодня число" in text or "какая дата" in text or "какое число" in text:
        return f"Сегодня {date_text}."
    if "какой сегодня день" in text:
        return f"Сегодня {weekdays[now.weekday()]}, {date_text}."
    return None


def status() -> list[dict]:
    return [
        {
            "name": skill.NAME,
            "title": skill.TITLE,
            "configured": skill.is_configured(),
            "description": skill.DESCRIPTION,
        }
        for skill in SKILLS
    ]


def try_handle(message: str) -> Optional[SkillAnswer]:
    """Пытается ответить без языковой модели. None — обычный чат."""
    time_answer = _time_answer(message)
    if time_answer:
        return SkillAnswer(time_answer, source="time")

    for skill in SKILLS:
        if not skill.matches(message):
            continue
        try:
            return SkillAnswer(skill.handle(message), source=skill.NAME)
        except Exception as exc:  # noqa: BLE001
            print(f"skill {skill.NAME} failed: {exc}", flush=True)
            return SkillAnswer(
                f"Сэр, навык «{skill.TITLE}» дал сбой: {exc}. "
                "Остальные системы в норме.",
                source=skill.NAME,
            )
    return None
