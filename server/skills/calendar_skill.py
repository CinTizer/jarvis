"""Календарь через CalDAV (Яндекс, Google, Nextcloud, Mail.ru)."""

from __future__ import annotations

import re
from datetime import datetime, timedelta
from typing import Optional

from . import common

NAME = "calendar"
TITLE = "Календарь"
DESCRIPTION = "События на сегодня и ближайшие дни через CalDAV."

BASE_URL = common.env("JARVIS_CALDAV_URL").rstrip("/")
USER = common.env("JARVIS_CALDAV_USER")
PASSWORD = common.env("JARVIS_CALDAV_PASSWORD")

KEYWORDS = ("календар", "встреч", "событи", "расписани", "на сегодня", "дела на")

PROPFIND = """<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop>
    <d:displayname/>
    <d:resourcetype/>
  </d:prop>
</d:propfind>"""

REPORT = """<?xml version="1.0" encoding="utf-8" ?>
<c:calendar-query xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">
  <d:prop>
    <d:getetag/>
    <c:calendar-data/>
  </d:prop>
  <c:filter>
    <c:comp-filter name="VCALENDAR">
      <c:comp-filter name="VEVENT">
        <c:time-range start="{start}" end="{end}"/>
      </c:comp-filter>
    </c:comp-filter>
  </c:filter>
</c:calendar-query>"""


def is_configured() -> bool:
    return bool(BASE_URL and USER and PASSWORD)


def matches(message: str) -> bool:
    return any(word in message.lower() for word in KEYWORDS)


def _not_configured() -> str:
    return (
        "Сэр, календарь ещё не подключён. Нужен адрес CalDAV, логин и пароль "
        "приложения в файле .env на ПК. После этого я буду показывать события "
        "на день и предупреждать о встречах."
    )


def _unfold(ics: str) -> list[str]:
    lines: list[str] = []
    for line in ics.replace("\r\n", "\n").split("\n"):
        if line.startswith((" ", "\t")) and lines:
            lines[-1] += line[1:]
        elif line:
            lines.append(line)
    return lines


def _parse_dt(value: str) -> Optional[datetime]:
    value = value.split(":")[-1].strip()
    for fmt in ("%Y%m%dT%H%M%SZ", "%Y%m%dT%H%M%S", "%Y%m%d"):
        try:
            parsed = datetime.strptime(value, fmt)
            return parsed if fmt.endswith("Z") else parsed
        except ValueError:
            continue
    return None


def _events_from(ics: str) -> list[tuple[datetime, str]]:
    events: list[tuple[datetime, str]] = []
    current: dict[str, str] = {}
    for line in _unfold(ics):
        if line.startswith("BEGIN:VEVENT"):
            current = {}
        elif line.startswith("END:VEVENT"):
            start = _parse_dt(current.get("DTSTART", ""))
            summary = current.get("SUMMARY", "").strip()
            if start and summary:
                events.append((start, summary))
            current = {}
        elif ":" in line:
            key, value = line.split(":", 1)
            key = key.split(";")[0].upper()
            current[key] = value
    return events


def _discover_calendars(client) -> list[str]:
    response = client.request(
        "PROPFIND",
        BASE_URL + "/",
        content=PROPFIND,
        headers={"Depth": "1", "Content-Type": "application/xml"},
    )
    response.raise_for_status()
    hrefs = re.findall(r"<[^>]*href[^>]*>([^<]+)</[^>]*href>", response.text)
    calendars = []
    for href in hrefs:
        href = href.strip()
        if not href.endswith("/"):
            continue
        if href.rstrip("/").endswith(BASE_URL.split("/")[-1]):
            continue
        calendars.append(href)
    return calendars or [BASE_URL + "/"]


def handle(message: str) -> str:
    if not is_configured():
        return _not_configured()

    now = datetime.now()
    start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    days = 7 if "недел" in message.lower() else 1
    end = start + timedelta(days=days)

    start_text = start.strftime("%Y%m%dT%H%M%S")
    end_text = end.strftime("%Y%m%dT%H%M%S")

    events: list[tuple[datetime, str]] = []
    with common.http(auth=(USER, PASSWORD)) as client:
        for calendar in _discover_calendars(client):
            response = client.request(
                "REPORT",
                calendar,
                content=REPORT.format(start=start_text, end=end_text),
                headers={"Depth": "1", "Content-Type": "application/xml"},
            )
            if response.status_code >= 400:
                continue
            events.extend(_events_from(response.text))

    if not events:
        if days == 1:
            return "Сэр, на сегодня в календаре ничего не запланировано."
        return "Сэр, на ближайшую неделю событий нет."

    events.sort()
    lines = []
    for moment, summary in events:
        if moment.date() == now.date():
            prefix = "сегодня"
        elif moment.date() == now.date() + timedelta(days=1):
            prefix = "завтра"
        else:
            prefix = moment.strftime("%d.%m")
        lines.append(f"{prefix} в {moment.strftime('%H:%M')} — {summary}")

    return common.clean_reply("Ваши события. " + ". ".join(lines) + ".")
