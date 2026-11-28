# 🦾 J.A.R.V.I.S. Mobile

> Личный Android-голосовой ИИ-ассистент. Локальный сервер + qwen2.5 + естественный голос + навыки + Discord/Telegram-боты.

[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
![Android](https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![Ollama](https://img.shields.io/badge/Ollama-000000?logo=ollama&logoColor=white)
![qwen2.5](https://img.shields.io/badge/model-qwen2.5%3A3b-blue)
![Cloudflare](https://img.shields.io/badge/Cloudflare-F38020?logo=cloudflare&logoColor=white)
![Telegram](https://img.shields.io/badge/Telegram-26A5E4?logo=telegram&logoColor=white)
![Discord](https://img.shields.io/badge/Discord-5865F2?logo=discord&logoColor=white)

**Подключение:** **Tailscale Funnel** `https://ctos.tail0b8358.ts.net` (бесплатно, публично, стабильно) / Cloudflare / локальная сеть — подробности ниже.

---

Полноценный Android-клиент для вашего Джарвиса: голосовой ввод, естественная
озвучка, стриминг ответов и история диалога. Работает поверх Ollama с моделью
`qwen2.5:3b`, доступен по официальному домену Cloudflare (quick Tunnel) из
любой сети и по домашнему адресу без VPN.

## Как это устроено

```
┌──────────────┐   HTTP/SSE    ┌──────────────────┐    HTTP    ┌──────────────┐
│  Android     │ ────────────▶ │  jarvis-api      │ ─────────▶ │   Ollama     │
│  (Flutter)   │  /api/chat    │  FastAPI, :8765  │            │ qwen2.5:3b   │
│  микрофон,   │ ◀──────────── │  + TTS (Google/  │            │   :11434     │
│  плеер, чат  │  токены + MP3 │    Edge/Piper)   │            └──────────────┘
└──────────────┘
```

- **`app/`** — Flutter-приложение (Android). Чат, голосовой ввод, озвучка,
  настройки, локальная история.
- **`server/`** — FastAPI-шлюз к Ollama и серверный синтез речи (Google,
  Edge, офлайн-Piper). Отдаёт поток ответа через SSE и аудио через `/api/tts`,
  ограничивает параллельные запросы и расход CPU.
- **Gradio-интерфейс не трогается** — он продолжает работать на порту 7860.

## Быстрый старт

### 1. Запустить сервер на ПК

```bash
cd "Default Project"
docker compose up -d --build
```

Проверка:

```bash
curl http://localhost:8765/api/health
```

Ожидаемый ответ: `"status": "ok"`, `"ollama": true`, `"model_present": true`.

Если Ollama у вас запущен не на хосте, а в отдельной Docker-сети, поменяйте
`OLLAMA_URL` в `docker-compose.yml` на `http://ollama_core:11434` и подключите
сервис к той же сети.

### 2. Открыть порт для телефона

```bash
sudo ufw allow 8765/tcp      # если включён ufw
```

Узнать адрес ПК в локальной сети:

```bash
hostname -I
```

Например: `192.168.0.14`.

#### Домен вместо IP

Официальный адрес сервера — Cloudflare Quick Tunnel:

```
https://transparency-experience-derived-newspaper.trycloudflare.com
```

Туннель запущен через `cloudflared` (systemd user service `cloudflared.service`)
на `http://127.0.0.1:8765`. Шифрование — Cloudflare/WARP, порт наружу не нужен.

Приложение пробует адреса по очереди и само выбирает рабочий:

1. `https://transparency-experience-derived-newspaper.trycloudflare.com` —
   Cloudflare quick Tunnel, работает везде;
2. `http://ctos.tail0b8358.ts.net:8765` — Tailscale (резерв);
3. `http://jarvis.192-168-0-14.sslip.io:8765` — домашний адрес без VPN (резерв);
4. `http://192.168.0.14:8765` — прямой IP на случай, если DNS недоступен.

Quick-tunnel URL меняется при каждом пересоздании туннеля — сервис
`cloudflared.service` перезапускается целиком, URL будет подхвачен заново.

Если IP компьютера изменится, поправьте цифры в домене `jarvis.192-168-0-14.sslip.io`
и в настройках приложения.

### 3. Установить APK на телефон

Готовый файл: `app/build/app/outputs/flutter-apk/app-release.apk`.

```bash
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
```

Либо скопируйте APK на телефон и откройте (разрешите установку из неизвестных
источников).

Телефон и ПК должны быть **в одной Wi-Fi сети**. Если адрес ПК изменился —
откройте в приложении «Настройки → Адрес API» и поправьте его.

### 4. Проверить связь

В приложении: «Настройки → Проверить соединение». Должно появиться сообщение
со списком моделей Ollama.

## Возможности приложения

- Потоковый ответ: текст появляется по мере генерации.
- Голосовой ввод: нажмите микрофон, говорите, нажмите на орб — запрос уйдёт.
- Естественная озвучка: Google (быстро) или нейроголос Microsoft Edge
  (живая интонация), с офлайн-резервом Piper; фразы звучат по мере генерации.
- Выбор голоса в настройках, скорость речи 60–140 %.
- Автопоиск обновлений: приложение само предлагает скачать новую версию.
- Автоматический откат на системный Android TTS, если ПК недоступен.
- Кнопка повтора озвучки на каждом ответе.
- История диалога хранится на телефоне (до 200 сообщений).
- Настройки: адрес сервера, API-токен, креативность, язык распознавания.
- Индикатор состояния ядра в шапке приложения.
- Тёмная тема в стиле Джарвиса, анимация «реактора».

## API сервера

| Метод | Путь | Описание |
|-------|------|----------|
| GET | `/api/health` | Состояние сервера, Ollama и TTS |
| GET | `/api/models` | Список моделей |
| GET | `/api/skills` | Навыки и их готовность |
| POST | `/api/chat` | Чат, поток SSE |
| GET | `/api/tts/voices` | Доступные нейроголоса |
| POST | `/api/tts` | Синтез речи, WAV |
| GET | `/apk` | Последний APK для установки с телефона |

Пример запроса:

```bash
curl -N http://localhost:8765/api/chat \
  -H 'Content-Type: application/json' \
  -d '{"message":"Привет, Джарвис","history":[],"temperature":0.7}'
```

Формат событий SSE:

```
data: {"type":"delta","text":"Сэр"}
data: {"type":"done","text":"Сэр, я к вашим услугам."}
data: {"type":"error","message":"..."}
```

### Нейросетевая озвучка

Три движка с автоматическим резервом:

| Голос | Движок | Особенности |
|-------|--------|-------------|
| `gtts:ru` | Google | По умолчанию. Естественная интонация, ~0,7 с на фразу |
| `edge:ru-RU-DmitryNeural` | Microsoft Edge | Самая живая речь, но синтез идёт 3–5 с |
| `piper:ru_RU-dmitri-medium` | Piper | Офлайн, ~0,3 с, звучит заметно роботичнее |

Если сетевой движок недоступен, сервер сам переключится на Piper, а если
недоступен и ПК — приложение перейдёт на системный TTS Android. Аудио
кэшируется на сервере, поэтому повторные фразы отдаются мгновенно.

```bash
curl -X POST http://localhost:8765/api/tts \
  -H 'Content-Type: application/json' \
  -d '{"text":"Добрый вечер, сэр.","voice":"gtts:ru","rate":1.0}' \
  -o speech.mp3
```

Голос выбирается в приложении: «Настройки → Голос». Старые идентификаторы
Piper (`ru_RU-dmitri-medium`) продолжают работать и ведут на нейроголос Edge.

### Навыки

Часть запросов обрабатывается на сервере без языковой модели — быстро и
предсказуемо. Готовые навыки:

| Навык | Пример запроса |
|-------|----------------|
| Погода | «Какая погода в Москве?» |
| Время и дата | «Который час?» |
| Заметки | «Напомни завтра в 9:00 позвонить в сервис» |
| Почта | «Проверь почту» (нужны IMAP/SMTP в `.env`) |
| Календарь | «Что у меня сегодня?» (нужен CalDAV) |
| Discord | «Что в Discord?» (нужен токен бота) |

Заметки хранятся в SQLite в каталоге `data/`. Пароли и токены задаются
только в `.env` на ПК и никогда не попадают в приложение. Отправка писем
и сообщений по умолчанию заблокирована: включите
`JARVIS_EMAIL_ALLOW_SEND` / `JARVIS_DISCORD_ALLOW_SEND` осознанно.

Проверить готовность навыков:

```bash
curl -s http://localhost:8765/api/skills | python3 -m json.tool
```

### Ограничения нагрузки

Чтобы Джарвис не забирал весь процессор и не плодил параллельные генерации:

- одновременно выполняется только один ответ модели; второй запрос ждёт до
  8 секунд, затем получает `429` с просьбой повторить;
- ответ ограничен 320 токенами, контекст — 4096, история — 16 сообщениями;
- чат — не больше 20 запросов в минуту с одного IP, озвучка — 60;
- контейнер `jarvis-api` ограничен 2 CPU и 1 ГБ памяти;
- Ollama держит модель в памяти 10 минут и выгружает её после простоя.

Текущие лимиты видны в `GET /api/health` в блоке `limits`.

## Установка APK с телефона

Соберите APK и положите его в `dist/JarvisMobile.apk`:

```bash
cp app/build/app/outputs/flutter-apk/app-release.apk dist/JarvisMobile.apk
```

Затем откройте в браузере телефона `http://<IP-ПК>:8765/apk` — скачается
и установится текущая версия. Обновления ставятся поверх без удаления,
если APK подписан тем же ключом.

## Переменные окружения

Скопируйте `.env.example` в `.env` и отредактируйте:

| Переменная | По умолчанию | Назначение |
|------------|--------------|------------|
| `JARVIS_MODEL` | `qwen2.5:3b` | Модель Ollama |
| `JARVIS_TEMPERATURE` | `0.7` | Креативность по умолчанию |
| `JARVIS_TTS_VOICE` | `gtts:ru` | Голос по умолчанию (`gtts:ru`, `edge:…`, `piper:…`) |
| `JARVIS_MAX_CONCURRENT_CHATS` | `1` | Одновременных ответов модели |
| `JARVIS_MAX_OUTPUT_TOKENS` | `320` | Предел длины ответа |
| `JARVIS_NUM_CTX` | `4096` | Контекст модели |
| `JARVIS_HISTORY_LIMIT` | `16` | Сколько сообщений истории учитывать |
| `JARVIS_NUM_THREAD` | `8` | Потоков CPU для модели |
| `JARVIS_RATE_LIMIT_CHAT` | `20` | Запросов чата с одного IP в минуту |
| `JARVIS_RATE_LIMIT_TTS` | `60` | Запросов озвучки с одного IP в минуту |
| `JARVIS_TTS_CONCURRENCY` | `2` | Параллельных синтезов Edge |
| `JARVIS_API_TOKEN` | пусто | Ключ доступа (заголовок `X-API-Key`) |
| `JARVIS_SKILLS` | `1` | Включить навыки |
| `JARVIS_TZ` | `Asia/Krasnoyarsk` | Часовой пояс |
| `JARVIS_CITY` | `Красноярск` | Город по умолчанию для погоды |
| `JARVIS_EMAIL_ADDRESS` | пусто | Адрес почты |
| `JARVIS_EMAIL_PASSWORD` | пусто | Пароль приложения |
| `JARVIS_IMAP_HOST` / `PORT` | пусто / `993` | Входящая почта |
| `JARVIS_SMTP_HOST` / `PORT` | пусто / `465` | Исходящая почта |
| `JARVIS_EMAIL_ALLOW_SEND` | `0` | Разрешить отправку писем |
| `JARVIS_CALDAV_URL` | пусто | Адрес календаря CalDAV |
| `JARVIS_CALDAV_USER` / `PASSWORD` | пусто | Доступ к календарю |
| `JARVIS_DISCORD_TOKEN` | пусто | Токен бота Discord |
| `JARVIS_DISCORD_ALLOW_SEND` | `0` | Разрешить сообщения в Discord |

Если ключ задан, впишите его в настройках приложения. Без ключа API открыт
для всей локальной сети.

## Сборка APK самостоятельно

```bash
cd app
export ANDROID_HOME=$HOME/Android/Sdk
export JAVA_HOME=$HOME/development/jdk17
flutter pub get
flutter build apk --release
```

Или воспользуйтесь скриптом из корня проекта:

```bash
./scripts/build_apk.sh
```

Приложение подписано ключом `app/android/app/jarvis-release.jks`
(данные в `app/android/key.properties`). Храните их: без этого ключа
обновления не установятся поверх старой версии.

## Частые проблемы

**«Нет связи с ядром» в приложении**
- Проверьте, что сервер запущен: `docker compose ps`.
- Откройте `http://<IP-ПК>:8765/api/health` в браузере телефона.
- Убедитесь, что телефон не в гостевой сети и роутер не включает изоляцию
  клиентов (AP isolation).
- Проверьте брандмауэр: порт 8765/tcp.

**«Распознавание речи недоступно»**
- Android использует системный `SpeechRecognizer`. На большинстве прошивок
  нужен приложение «Google» и интернет для русского языка.
- Выдайте приложению разрешение на микрофон в системных настройках.
- На прошивках без сервисов Google голосовой ввод может не работать;
  текстовый чат при этом полностью функционален.

**Нет голоса при озвучке**
- По умолчанию используется нейроголос с ПК. Проверьте кнопкой
  «Проверить голос» в настройках приложения.
- Если ПК недоступен, приложение переключается на системный Android TTS.
  Для него установите русский голосовой пакет: «Настройки Android →
  Система → Языки и ввод → Синтез речи».
- Логи сервера озвучки: `docker compose logs jarvis-api | grep TTS`.

**Порт 8765 занят**
- Поменяйте левую часть в `ports` в `docker-compose.yml`, например `"8766:8000"`,
  и укажите новый порт в настройках приложения.

## Структура проекта

```
.
├── app/                     # Flutter-приложение
│   ├── lib/
│   │   ├── models/          # модель сообщения
│   │   ├── screens/         # чат и настройки
│   │   ├── services/        # HTTP/SSE и речь
│   │   ├── settings/        # хранилище настроек
│   │   ├── state/           # состояние чата и истории
│   │   ├── widgets/         # орб, пузыри сообщений
│   │   ├── main.dart
│   │   └── theme.dart
│   └── android/
├── server/                  # FastAPI-шлюз к Ollama + Piper TTS
├── docker-compose.yml
└── scripts/
```