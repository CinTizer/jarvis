# J.A.R.V.I.S. PC — Windows

Лёгкий десктоп-клиент для Windows к серверу Джарвиса.

- **Сервер**: `https://ctos.tail0b8358.ts.net` (Tailscale Funnel; переопределяется
  `--dart-define=JARVIS_SERVER=http://192.168.0.14:8766`).
- **Что умеет сейчас (v0.1.0)**: статус `/api/health`, чат `/api/chat` (SSE-стриминг),
  модель `qwen2.5:3b`, навыки сервера, `Enter` — отправить.
- **Голос/системный TTS Windows** и обновления — добавить позже.

## Сборка под Windows (на машине с Windows!)
Flutter не собирает `.exe` под Windows из Linux. На Windows + Visual Studio:

```bat
cd pc\JarvisPC
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release
REM результат: build\windows\x64\runner\Release\
```
Запуск без сборки:
```bat
flutter run -d windows
```

**На Linux я подготовил проект и проверил `flutter analyze` (ошибок нет),
но `.exe` собрать не могу — нужна Windows-машина.**
