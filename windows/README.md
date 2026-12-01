# Jarvis для ПК (Windows)

Отдельная часть Джарвиса под **Windows**. **Архитектура — Avalonia (C#/.NET), НЕ Flutter, НЕ Go, НЕ .NET WinForms!**
**Отличный дизайн** (Fluent dark, карточки, шапка, статус, плавный стриминг). Кросс-платформенная, и **`.exe` под Windows собирается ИЗ LINUX!**
Android `app/`, сервер `server/`, Discord/Telegram-боты не затрагиваются.

## Что получилось
- **`JarvisPC.exe`: `PE32+ executable for MS Windows 6.00 (GUI), x86-64`, ~43 МБ**, `PublishSingleFile`, `--self-contained`, `WinExe`, **без .NET на Windows**.
- `net8.0`, `Avalonia 11.3.6` (`Avalonia.Desktop`, `Avalonia.Themes.Fluent`), `FluentTheme`, `RequestedThemeVariant="Dark"`.
- **Дизайн**: `J.A.R.V.I.S. PC`, подзаголовок, `● В сети · model`, `MultiEdit`-стиль `TextBox` read-only `Cascadia Mono`, панели, кнопки `Отправить ▶`/`Очистить`, статус-строка.
- **Плавный вывод текста**: `/api/chat` SSE `delta`→дописывание, `Dispatcher.UIThread`, автопрокрутка. `Enter` — отправить, `exit`/`выход`.
- `JARVIS_SERVER` (`https://ctos.tail0b8358.ts.net`, `http://192.168.0.14:8766`), `JARVIS_API_TOKEN`, `/api/health`.

## Сборка (из Linux!)
```bash
cd windows/JarvisPC
docker run --rm -v "$PWD":/w -w /w mcr.microsoft.com/dotnet/sdk:8.0 \
  sh -c "dotnet publish -c Release -r win-x64 --self-contained true -o /w/single"
# → single/JarvisPC.exe (PE32+ GUI, single-file). Windows + .NET НЕ нужны!
```
**Кросс-компиляция `dotnet publish -r win-x64` из Linux.** `.NET SDK 8` (Docker `mcr.microsoft.com/dotnet/sdk:8.0`, без `WithInterFont`, `ScrollViewer.VerticalScrollBarVisibility`, `Watermark`).

> Собирается + `PE32+ GUI`. **Отсюда нельзя увидеть рендеринг Windows**; точные нюансы Avalonia могут потребовать микроправки.
