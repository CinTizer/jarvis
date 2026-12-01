# Jarvis для Windows — структура

**Windows-часть — отдельная, на Avalonia (C#/.NET, НЕ Flutter/НЕ Go!), собирается ИЗ LINUX в `.exe`.**

Jarvis-сервер (`server/`) остаётся единым источником истины (FastAPI + Ollama; на Windows → Docker Desktop).
Клиенты поверх API `/api/health`, `/api/chat` (SSE), `/api/tts`, `/api/version`, `/apk`.
**Android `app/`, Discord/Telegram-боты не удалены.**

```
server/                 # FastAPI + Ollama + навыки + Discord/Telegram (Docker)
windows/                # Windows-приложение «Jarvis PC»
  JarvisPC/             #   Go Windows → JarvisPC.exe (без CGO, из Linux)
  README.md
scripts/windows/
  enable-ssh.ps1        #   от админа: включить OpenSSH + ключ jarvisos-build + firewall :22
  build.sh              #   GOOS=windows go build -o JarvisPC.exe (Docker golang, из Linux)
app/                    # Android-клиент (работает)
dist/                   # собранные APK
```

## Домен (всё то же)
`https://ctos.tail0b8358.ts.net` → `jarvis-api :8766`. Переопределить `JARVIS_SERVER=http://192.168.0.14:8766`; `JARVIS_API_TOKEN`.

## Сборка JarvisPC.exe ИЗ LINUX (без Windows-машины!)
```bash
cd windows/JarvisPC
docker run --rm -v "$PWD":/w -w /w -e GOOS=windows -e GOARCH=amd64 -e CGO_ENABLED=0 golang:1.23 \
  go build -o JarvisPC.exe .
# или ./scripts/windows/build.sh
```
Самодостаточный `.exe`, без CGO, без зависимостей. Go можно и скачать в ~/. На Windows-машине не нужно ничего, кроме самого `.exe`.

## Доступ к Windows-ноуту (опционально)
`100.115.206.26`, `desktop-2fr381i`. На ноуте от админа: `.\scripts\windows\enable-ssh.ps1`. Потом `ssh <winuser>@100.115.206.26`. RDP 3389 + SMB 445 уже открыты.
