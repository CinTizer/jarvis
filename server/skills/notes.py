"""Заметки и напоминания в локальной SQLite."""

from __future__ import annotations

import re
import sqlite3
from datetime import datetime
from pathlib import Path

from . import common

NAME = "notes"
TITLE = "Заметки и напоминания"
DESCRIPTION = "Личные заметки и напоминания, хранятся на ПК в SQLite."

DB_PATH = Path(common.env("JARVIS_DB_PATH", "/data/jarvis.db"))

KEYWORDS = (
    "напомни", "напоминание", "напоминания",
    "заметк", "запиши", "запомни",
    "что я записал", "мои заметки", "список заметок",
)


def is_configured() -> bool:
    return True


def matches(message: str) -> bool:
    return any(word in message.lower() for word in KEYWORDS)


def _connect() -> sqlite3.Connection:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(DB_PATH)
    connection.execute(
        """
        CREATE TABLE IF NOT EXISTS notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            text TEXT NOT NULL,
            due TEXT,
            done INTEGER NOT NULL DEFAULT 0,
            created TEXT NOT NULL
        )
        """
    )
    connection.commit()
    return connection


def _extract_text(message: str) -> str:
    text = message.strip().rstrip("?.!")
    text = re.sub(
        r"^(джарвис[,\s]*)?(пожалуйста[,\s]*)?"
        r"(напомни(?:\s+мне)?|запиши|запомни|создай заметку|добавь заметку)\s*",
        "",
        text,
        flags=re.IGNORECASE,
    )
    text = re.sub(r"^что\s+(?:мне\s+)?(?:нужно\s+)?сделать[,\s]*", "", text,
                  flags=re.IGNORECASE)
    return text.strip()


def _show(connection: sqlite3.Connection, limit: int = 10) -> str:
    rows = connection.execute(
        "SELECT id, text, due FROM notes WHERE done = 0 "
        "ORDER BY id DESC LIMIT ?",
        (limit,),
    ).fetchall()
    if not rows:
        return "Сэр, активных заметок нет."
    lines = []
    for note_id, text, due in rows:
        when = f", срок: {due}" if due else ""
        lines.append(f"{note_id}. {text}{when}")
    return "Ваши заметки. " + ". ".join(lines) + "."


def handle(message: str) -> str:
    lower = message.lower()

    if any(
        phrase in lower
        for phrase in ("что я записал", "мои заметки", "список заметок",
                       "покажи заметки", "какие заметки")
    ):
        with _connect() as connection:
            return common.clean_reply(_show(connection))

    if "заметк" in lower and any(
        word in lower for word in ("мои", "список", "покажи", "какие", "что я")
    ):
        with _connect() as connection:
            return common.clean_reply(_show(connection))

    text = _extract_text(message)
    if not text:
        with _connect() as connection:
            return common.clean_reply(_show(connection))

    due = None
    when = common.parse_when(message)
    if any(word in lower for word in ("завтра", "сегодня", "послезавтра")) or re.search(
        r"\b\d{1,2}[:.]\d{2}\b", message
    ):
        if when:
            due = when.strftime("%Y-%m-%d %H:%M")

    # Убираем из текста временную привязку, чтобы она не дублировалась.
    text = re.sub(
        r"\b(сегодня|завтра|послезавтра)\b(?:\s+в\s+\d{1,2}[:.]\d{2})?",
        "",
        text,
        flags=re.IGNORECASE,
    ).strip(" ,")

    with _connect() as connection:
        cursor = connection.execute(
            "INSERT INTO notes (text, due, created) VALUES (?, ?, ?)",
            (text, due, datetime.now().isoformat(timespec="minutes")),
        )
        connection.commit()
    suffix = f" Срок — {due}." if due else ""
    return f"Записал, сэр: {text}.{suffix}"
