"""Почта: чтение через IMAP, отправка через SMTP.

Доступы задаются только в .env на ПК. Для Gmail/Яндекса/Mail.ru нужен
пароль приложения, а не основной пароль от аккаунта.
"""

from __future__ import annotations

import email
import imaplib
import re
import smtplib
from email.header import decode_header
from email.message import EmailMessage
from email.utils import parseaddr

from . import common

NAME = "email"
TITLE = "Почта"
DESCRIPTION = "Чтение входящих и отправка писем (IMAP/SMTP, пароль приложения)."

ADDRESS = common.env("JARVIS_EMAIL_ADDRESS")
PASSWORD = common.env("JARVIS_EMAIL_PASSWORD")
IMAP_HOST = common.env("JARVIS_IMAP_HOST")
IMAP_PORT = int(common.env("JARVIS_IMAP_PORT", "993"))
SMTP_HOST = common.env("JARVIS_SMTP_HOST")
SMTP_PORT = int(common.env("JARVIS_SMTP_PORT", "465"))

KEYWORDS = ("почт", "письм", "email", "имейл", "входящ")
EMAIL_PATTERN = re.compile(
    r"\b(почт(а|е|у|ы|ой|ов|ово|ам|ами)|письм|email|имейл|входящ)",
    re.IGNORECASE,
)


def is_configured() -> bool:
    return bool(ADDRESS and PASSWORD and IMAP_HOST)


def matches(message: str) -> bool:
    return EMAIL_PATTERN.search(message) is not None


def _not_configured() -> str:
    return (
        "Сэр, почтовый модуль ещё не подключён. Нужно указать адрес, пароль "
        "приложения и адреса IMAP/SMTP в файле .env на ПК. "
        "После этого я смогу читать входящие и отправлять письма."
    )


def _decode(value: str | None) -> str:
    if not value:
        return ""
    parts = []
    for chunk, encoding in decode_header(value):
        if isinstance(chunk, bytes):
            parts.append(chunk.decode(encoding or "utf-8", errors="replace"))
        else:
            parts.append(chunk)
    return " ".join(parts)


def _fetch_last(limit: int = 5) -> list[dict]:
    with imaplib.IMAP4_SSL(IMAP_HOST, IMAP_PORT) as imap:
        imap.login(ADDRESS, PASSWORD)
        imap.select("INBOX")
        status, data = imap.search(None, "ALL")
        if status != "OK":
            return []
        ids = data[0].split()[-limit:][::-1]
        letters = []
        for message_id in ids:
            status, payload = imap.fetch(message_id, "(RFC822)")
            if status != "OK" or not payload:
                continue
            raw = payload[0][1]
            message = email.message_from_bytes(raw)
            letters.append(
                {
                    "from": _decode(message.get("From")),
                    "subject": _decode(message.get("Subject")) or "(без темы)",
                    "date": message.get("Date", ""),
                }
            )
        return letters


def _send(to: str, subject: str, body: str) -> None:
    message = EmailMessage()
    message["From"] = ADDRESS
    message["To"] = to
    message["Subject"] = subject
    message.set_content(body)

    with smtplib.SMTP_SSL(SMTP_HOST, SMTP_PORT) as smtp:
        smtp.login(ADDRESS, PASSWORD)
        smtp.send_message(message)


def _parse_send(message: str) -> tuple[str, str, str] | None:
    addresses = re.findall(r"[\w.+-]+@[\w-]+\.[\w.-]+", message)
    if not addresses:
        return None
    body = message
    for prefix in ("отправь письмо", "напиши письмо", "отправь на"):
        body = re.sub(prefix, "", body, flags=re.IGNORECASE)
    body = body.replace(addresses[0], "")
    subject_match = re.search(r"тем[аоы][:\s]+([^.,;]+)", message, re.IGNORECASE)
    subject = subject_match.group(1).strip() if subject_match else "Сообщение от Джарвиса"
    body = re.sub(r"тем[аоы][:\s]+[^.,;]+", "", body, flags=re.IGNORECASE)
    body = re.sub(r"^\s*(с|с текстом|текст)[:\s]+", "", body, flags=re.IGNORECASE)
    body = re.sub(r"\bподтверждаю\b", "", body, flags=re.IGNORECASE)
    return addresses[0], subject, body.strip(" ,.") or subject


def handle(message: str) -> str:
    if not is_configured():
        return _not_configured()

    lower = message.lower()

    if any(word in lower for word in ("отправь", "напиши письмо", "отправить")):
        parsed = _parse_send(message)
        if not parsed:
            return "Сэр, укажите адрес получателя в формате name@example.com."
        to, subject, body = parsed

        # Опасное действие: без явного подтверждения не отправляем.
        if not common.enabled("JARVIS_EMAIL_ALLOW_SEND"):
            return (
                f"Сэр, письмо для {to} готово, тема «{subject}». "
                "Отправка отключена настройкой безопасности. "
                "Разрешите её в .env, когда будете готовы."
            )
        if "подтверждаю" not in lower:
            return (
                f"Сэр, письмо для {to} готово, тема «{subject}». "
                "Повторите команду со словом «подтверждаю», чтобы отправить."
            )
        _send(to, subject, body)
        return f"Письмо для {to} отправлено, сэр."

    letters = _fetch_last(5)
    if not letters:
        return "Сэр, в почтовом ящике нет писем."
    lines = []
    for letter in letters:
        sender = parseaddr(letter["from"])[1] or letter["from"]
        lines.append(f"от {sender}: {letter['subject']}")
    return "Последние письма. " + ". ".join(lines) + "."
