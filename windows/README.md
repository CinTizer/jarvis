# Jarvis для ПК (Windows)

Отдельная часть Джарвиса под **Windows**. **Архитектура — Go + `winc`, НЕ Flutter!**, **без CGO**,
собирается **из Linux** в самодостаточный `JarvisPC.exe`. Android `app/`, сервер `server/`,
Discord/Telegram-боты не затрагиваются.

## Что получилось
- **`JarvisPC.exe`: PE32+ Windows GUI x86-64, ~8 МБ**, `-ldflags="-H windowsgui"`, без зависимостей.
- **Обычный дизайн**: окно `J.A.R.V.I.S. PC — Windows`, шапка, статус `В сети · model=qwen2.5:3b`,
  область диалога (`MultiEdit`, только чтение), поле ввода, кнопка `Отправить`, статус-строка.
- **Плавный вывод текста**: `/api/chat` SSE — ответ **дописывается токен за токеном** с плавной прокруткой.
- `exit`/`выход`. `JARVIS_SERVER` (`https://ctos.tail0b8358.ts.net`, по умолчанию; `http://192.168.0.14:8766`), `JARVIS_API_TOKEN`.

## Сборка (из Linux!)
```bash
cd windows/JarvisPC
docker run --rm -v "$PWD":/w -w /w -e GOOS=windows -e GOARCH=amd64 -e CGO_ENABLED=0 golang:1.23 \
  sh -c "go mod tidy && go build -ldflags='-H windowsgui' -o JarvisPC.exe ."
```
**Кросс-компиляция `GOOS=windows CGO_ENABLED=0`, без Windows/Visual Studio.** Зависимость `github.com/tadvi/winc`.

> Собирается и проверяется, что это `PE32+ GUI`. **Отсюда нельзя увидеть рендеринг Windows** (нет Windows-машины
> и визуальной проверки); точные нюансы `winc` могут потребовать микроправки на месте.
