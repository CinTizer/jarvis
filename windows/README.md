# Jarvis для ПК (Windows)

Отдельная часть Джарвиса под **Windows**. **Архитектура — Go (не Flutter!)**, собирается
**из Linux** в самодостаточный `JarvisPC.exe` (`GOOS=windows`, без CGO, без зависимостей).
Android-приложение `app/`, сервер `server/`, Discord/Telegram-боты не затрагиваются.

## Сборка (из Linux!)
```bash
# вариант без установки Go — через Docker:
cd windows/JarvisPC
docker run --rm -v "$PWD":/w -w /w -e GOOS=windows -e GOARCH=amd64 -e CGO_ENABLED=0 golang:1.23 \
  go build -o JarvisPC.exe .
# или ./scripts/windows/build.sh
```

## Запуск на Windows
```bat
set JARVIS_SERVER=https://ctos.tail0b8358.ts.net
JarvisPC.exe
```
- сервер по умолчанию `https://ctos.tail0b8358.ts.net` (Tailscale Funnel → `jarvis-api :8766`);
- `JARVIS_SERVER=http://192.168.0.14:8766`, `JARVIS_API_TOKEN=...` по желанию;
- чат по строкам, SSE-стриминг `/api/chat`, `/api/health`, `exit`/`выход`.
- Windows-голос и графический интерфейс — добавить следующими плагинами/пакетами.
