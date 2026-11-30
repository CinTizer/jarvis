# Jarvis для Windows — структура

Jarvis-сервер (`server/`) остаётся единым источником истины (FastAPI + Ollama,
Docker Desktop на Windows тоже работает). Клиенты — поверх API `/api/health`,
`/api/chat` (SSE), `/api/tts`, `/api/version`, `/apk`.

```
server/                 # FastAPI + Ollama + навыки + Discord/Telegram-боты (Docker)
windows/                # Windows-приложение «Jarvis PC»
  JarvisPC/             #   Flutter Windows (Win32 runner, windows/)
  README.md
scripts/windows/
  enable-ssh.ps1        #   от админа: включить OpenSSH + ключ jarvisos-build
  build.ps1             #   flutter build windows --release → JarvisPC.exe
  run.ps1               #   flutter run -d windows
app/                    # Android-клиент (работает, не удалён)
dist/                   # собранные APK
```

## Официальный домен (всё то же)
`https://ctos.tail0b8358.ts.net` → `jarvis-api :8766`. Переопределить:
`flutter run -d windows --dart-define=JARVIS_SERVER=http://192.168.0.14:8766`.

## Сборка JarvisPC.exe (ТОЛЬКО на Windows!)
Flutter **не компилирует Windows-бинарник из Linux**, поэтому `.exe` делается на Windows-машине
(или на ноутбуке `100.115.206.26`, `desktop-2fr381i`, когда до неё есть remote-shell):
```powershell
winget install Microsoft.VisualStudio.2022.BuildTools --override "--add Microsoft.VisualStudio.Workload.VCTools"
winget install Flutter.Flutter
.\scripts\windows\build.ps1
```

## Доступ к Windows-ноутбуку с Linux-хоста (чтобы собирать удалённо)
1. На ноуте от админа: `.\scripts\windows\enable-ssh.ps1`
2. С хоста: `ssh <windows-user>@100.115.206.26`
3. Потом `flutter build windows`, запуск, выкладка `JarvisPC.exe`.

RDP `3389`/SMB `445` уже открыты; нужна SSH-оболочка (сейчас `22` закрыт) или WinRM.
