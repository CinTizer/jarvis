"""Погода через wttr.in: без ключей и регистрации."""

from __future__ import annotations

import re

from . import common

NAME = "weather"
TITLE = "Погода"
DESCRIPTION = "Текущая погода и прогноз на 3 дня через wttr.in."

DEFAULT_CITY = common.env("JARVIS_CITY", "Красноярск")
KEYWORDS = ("погод", "температур", "дожд", "снег", "ветер", "прогноз")

DAYS = ("Сегодня", "Завтра", "Послезавтра")

RU_CONDITIONS = {
    "sunny": "ясно",
    "clear": "ясно",
    "partly cloudy": "переменная облачность",
    "cloudy": "облачно",
    "overcast": "пасмурно",
    "mist": "дымка",
    "fog": "туман",
    "freezing fog": "ледяной туман",
    "patchy rain nearby": "местами дождь",
    "patchy rain possible": "возможен дождь",
    "light drizzle": "слабая морось",
    "light rain": "небольшой дождь",
    "moderate rain": "дождь",
    "heavy rain": "сильный дождь",
    "light rain shower": "небольшой ливень",
    "moderate or heavy rain shower": "сильный ливень",
    "patchy snow nearby": "местами снег",
    "patchy snow possible": "возможен снег",
    "light snow": "небольшой снег",
    "moderate snow": "снег",
    "heavy snow": "сильный снег",
    "blizzard": "метель",
    "thundery outbreaks possible": "возможна гроза",
    "patchy light rain with thunder": "местами дождь с грозой",
}


def _plural(value: int, one: str, few: str, many: str) -> str:
    number = abs(int(value)) % 100
    if 11 <= number <= 19:
        return many
    number %= 10
    if number == 1:
        return one
    if 2 <= number <= 4:
        return few
    return many


def _degrees(value: int | str) -> str:
    number = int(value)
    return f"{number} {_plural(number, 'градус', 'градуса', 'градусов')}"


def _percent(value: int | str) -> str:
    number = int(value)
    return f"{number} {_plural(number, 'процент', 'процента', 'процентов')}"



def is_configured() -> bool:
    return True


def matches(message: str) -> bool:
    return any(word in message.lower() for word in KEYWORDS)


def _city_from(message: str) -> str:
    text = message.strip().rstrip("?.!")
    patterns = [
        r"погод\w*\s+(?:в|во|на)\s+([А-Яа-яЁёA-Za-z\- ]{2,40})",
        r"(?:в|во)\s+([А-Яа-яЁёA-Za-z\- ]{2,40})$",
        r"прогноз\s+(?:погоды\s+)?(?:в|во)?\s*([А-Яа-яЁёA-Za-z\- ]{2,40})",
    ]
    for pattern in patterns:
        match = re.search(pattern, text, re.IGNORECASE)
        if match:
            city = match.group(1).strip()
            city = re.sub(
                r"\s+(сегодня|завтра|послезавтра|на|сейчас|пожалуйста)$",
                "",
                city,
                flags=re.IGNORECASE,
            )
            if city:
                return city
    return DEFAULT_CITY


def _description(block: dict) -> str:
    for key in ("lang_ru", "weatherDesc"):
        value = block.get(key)
        if isinstance(value, list) and value:
            item = value[0]
            if isinstance(item, dict) and item.get("value"):
                text = item["value"].strip().lower()
                return RU_CONDITIONS.get(text, text)
    return ""


def handle(message: str) -> str:
    city = _city_from(message)
    with common.http() as client:
        response = client.get(
            f"https://wttr.in/{city}",
            params={"format": "j1", "lang": "ru"},
        )
        response.raise_for_status()
        data = response.json()

    current = data["current_condition"][0]
    parts = [
        f"В городе {city} сейчас {_degrees(current['temp_C'])}, "
        f"{_description(current) or 'без осадков'}. "
        f"Ощущается как {_degrees(current['FeelsLikeC'])}, влажность "
        f"{current['humidity']} процентов, ветер {current['windspeedKmph']} "
        "километров в час."
    ]

    for index, day in enumerate(data.get("weather", [])[:3]):
        hourly = day["hourly"][4] if len(day["hourly"]) > 4 else day["hourly"][0]
        day_text = _description(hourly) or _description(day) or "без осадков"
        chance = max(
            int(hourly.get("chanceofrain", 0)),
            int(hourly.get("chanceofsnow", 0)),
        )
        parts.append(
            f"{DAYS[index]}: температура от {day['mintempC']} до "
            f"{day['maxtempC']} градусов, {day_text}, вероятность осадков "
            f"{_percent(chance)}."
        )

    return common.clean_reply(" ".join(parts))
