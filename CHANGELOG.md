# Changelog

Все заметные изменения Джарвиса.

## [1.2.5] — Jarvis Mobile

### Добавлено
- **Официальный стабильный бесплатный домен:** Tailscale Funnel
  `https://ctos.tail0b8358.ts.net` → публичный HTTPS → `jarvis-api :8766`.
  Работает из любой сети, без проброса портов/Rostelecom.
- Автопоиск обновлений (`/api/version` → `/apk`).
- **Discord-бот** `jarvis-discord` и **Telegram-бот** `jarvis-telegram` (отдельные контейнеры).
- Telegram-профиль бота `@jarvis_byct_bot`, навык Discord с подтверждением «подтверждаю».
- GitHub-репозиторий, README-бейджи, LICENSE (MIT), `.gitignore`, примеры `.env.example`/`key.properties.example`.

### Изменено
- Модель Ollama → **qwen2.5:3b**.
- Озвучка → **Google (gtts) / Microsoft Edge**, офлайн-резерв **Piper**, затем Android TTS.
- Порт **jarvis-api :8766** (на хосте; внутри контейнера 8000). Порт 8765 занят PhoneBoxAgent.
- Ограничения нагрузки: 1 одновременный чат, 320 токенов, ctx 4096, история 16,
  20/мин чат, 60/мин TTS, 8 потоков, контейнер 2 CPU / 1 ГБ.

## [1.1.0] — Jarvis Mobile
- Базовый голосовой Android-клиент (Flutter), Piper TTS, подписанный APK.

## [1.0.0]
- Первый релиз.
