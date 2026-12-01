// Jarvis PC — Windows-нативное GUI (Go + winc, БЕЗ CGO). Улучшенный дизайн.
//
// Отдельная Windows-часть Джарвиса. Не Android, не Flutter, не .NET.
// Кросс-компилируется ИЗ LINUX в JarvisPC.exe (GOOS=windows, CGO_ENABLED=0,
// -ldflags="-H windowsgui"). На Windows ничего, кроме .exe.
// Плавный потоковый вывод (/api/chat SSE), панели, секции, шрифты, статус.
//
// Сервер: https://ctos.tail0b8358.ts.net (Tailscale Funnel → jarvis-api :8766).
// JARVIS_SERVER=http://192.168.0.14:8766 ; JARVIS_API_TOKEN=...
package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/tadvi/winc"
)

const defaultServer = "https://ctos.tail0b8358.ts.net"

func serverURL() string {
	if v := strings.TrimSpace(os.Getenv("JARVIS_SERVER")); v != "" {
		return strings.TrimRight(v, "/")
	}
	return defaultServer
}

var (
	server    = serverURL()
	client    = &http.Client{Timeout: 180 * time.Second}
	outMu     sync.Mutex
	streaming bool
)

// Шрифты
var (
	fontTitle  = winc.NewFont("Segoe UI Semibold", 15, winc.FontBold)
	fontSub    = winc.NewFont("Segoe UI", 10, 0)
	fontBody   = winc.NewFont("Segoe UI", 11, 0)
	fontOutput = winc.NewFont("Cascadia Mono", 10, 0)
	fontStatus = winc.NewFont("Segoe UI", 9, 0)
)

const (
	margin = 14
	winW   = 1120
	winH   = 780
)

func main() {
	window := winc.NewForm(nil)
	window.SetSize(winW, winH)
	window.SetText("J.A.R.V.I.S. PC — Windows")

	// ============ ШАПКА ============
	header := winc.NewPanel(window)
	header.SetPos(0, 0)
	header.SetSize(winW, 84)

	title := winc.NewLabel(header)
	title.SetText("J.A.R.V.I.S. PC")
	title.SetPos(margin, 12)
	title.SetSize(520, 26)
	title.SetFont(fontTitle)

	subtitle := winc.NewLabel(header)
	subtitle.SetText("Личный ИИ-ассистент · Windows · Go + winc · qwen2.5:3b")
	subtitle.SetPos(margin, 42)
	subtitle.SetSize(640, 18)
	subtitle.SetFont(fontSub)

	status := winc.NewLabel(header)
	status.SetText("Сервер: " + server)
	status.SetPos(margin, 62)
	status.SetSize(880, 16)
	status.SetFont(fontStatus)

	// ============ ДИАЛОГ ============
	section := winc.NewLabel(window)
	section.SetText("ДИАЛОГ")
	section.SetPos(margin, 96)
	section.SetSize(200, 16)
	section.SetFont(fontSub)

	output := winc.NewMultiEdit(window)
	output.SetPos(margin, 118)
	output.SetSize(winW-2*margin, winH-118-150)
	output.SetReadOnly(true)
	output.SetFont(fontOutput)
	output.SetText(welcomeText())

	// ============ ПАНЕЛЬ ВВОДА ============
	inputPanel := winc.NewPanel(window)
	inputPanel.SetPos(0, winH-140)
	inputPanel.SetSize(winW, 140)

	hint := winc.NewLabel(inputPanel)
	hint.SetText("Спросите Джарвиса…")
	hint.SetPos(margin, 8)
	hint.SetSize(400, 16)
	hint.SetFont(fontSub)

	input := winc.NewEdit(inputPanel)
	input.SetPos(margin, 30)
	input.SetSize(winW-2*margin-300, 64)
	input.SetFont(fontBody)

	send := winc.NewPushButton(inputPanel)
	send.SetText("Отправить  ▶")
	send.SetPos(winW-margin-280, 30)
	send.SetSize(150, 30)
	send.SetFont(fontBody)

	clearBtn := winc.NewPushButton(inputPanel)
	clearBtn.SetText("Очистить")
	clearBtn.SetPos(winW-margin-120, 30)
	clearBtn.SetSize(110, 30)
	clearBtn.SetFont(fontBody)

	// ============ СТАТУС-БАР ============
	state := winc.NewLabel(inputPanel)
	state.SetText("Готов. Ctrl+Enter — отправить · exit — выход · exit/выход")
	state.SetPos(margin, 104)
	state.SetSize(winW-2*margin, 16)
	state.SetFont(fontStatus)

	// ============ ЛОГИКА ============
	appendText := func(s string) {
		outMu.Lock()
		defer outMu.Unlock()
		output.SetText(output.Text() + s)
		winc.PostMessages()
	}
	setState := func(s string) { state.SetText(s); winc.PostMessages() }

	sendMessage := func() {
		text := strings.TrimSpace(input.Text())
		if text == "" {
			return
		}
		if strings.EqualFold(text, "exit") || strings.EqualFold(text, "выход") {
			winc.Exit()
			return
		}
		input.SetText("")
		if streaming {
			return
		}
		streaming = true
		setState("● Джарвис думает…")
		appendText("\n\n┌─ Вы\n│ " + indent(text) + "\n└────\n\n► Jarvis\n")

		go func(msg string) {
			chatStream(msg, appendText)
			appendText("\n")
			streaming = false
			setState("✓ Готов. Ctrl+Enter — отправить · exit — выход")
		}(text)
	}

	send.OnClick().Bind(func(e *winc.Event) { sendMessage() })
	clearBtn.OnClick().Bind(func(e *winc.Event) {
		outMu.Lock()
		output.SetText(welcomeText())
		outMu.Unlock()
		setState("Диалог очищен.")
		winc.PostMessages()
	})

	// первичная проверка связи
	go func() {
		if model, ok := health(server); ok {
			setState("● В сети · model=" + model + " · " + server)
		} else {
			setState("○ Нет связи с сервером: " + server)
		}
	}()

	window.Center()
	window.Show()
	window.OnClose().Bind(func(arg *winc.Event) { winc.Exit() })

	winc.RunMainLoop()
}

func welcomeText() string {
	return "J.A.R.V.I.S. PC — Windows\n" +
		strings.Repeat("─", 60) + "\n\n" +
		"Готов. Один общий сервер, чистый дизайн, плавный вывод ответа.\n" +
		"Пишите внизу. `exit` / `выход` — выйти.\n"
}

func indent(s string) string {
	return strings.ReplaceAll(s, "\n", "\n│ ")
}

func health(server string) (string, bool) {
	resp, err := client.Get(server + "/api/health")
	if err != nil {
		return "", false
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	var data map[string]any
	_ = json.Unmarshal(body, &data)
	model, _ := data["model"].(string)
	return model, resp.StatusCode == http.StatusOK
}

// chatStream отправляет сообщение на /api/chat (SSE) и плавно дописывает токены.
func chatStream(message string, onToken func(string)) {
	payload, _ := json.Marshal(map[string]any{
		"message":     message,
		"history":     []any{},
		"temperature": 0.7,
	})
	req, err := http.NewRequest(http.MethodPost, server+"/api/chat", bytes.NewReader(payload))
	if err != nil {
		onToken("Ошибка запроса: " + err.Error())
		return
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "text/event-stream")
	if token := strings.TrimSpace(os.Getenv("JARVIS_API_TOKEN")); token != "" {
		req.Header.Set("X-API-Key", token)
	}

	resp, err := client.Do(req)
	if err != nil {
		onToken("Не удалось связаться с сервером: " + err.Error())
		return
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		b, _ := io.ReadAll(io.LimitReader(resp.Body, 8192))
		onToken(fmt.Sprintf("Сервер ответил %d: %s", resp.StatusCode, strings.TrimSpace(string(b))))
		return
	}

	var full strings.Builder
	scanner := bufio.NewScanner(resp.Body)
	scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)
	for scanner.Scan() {
		line := scanner.Text()
		if !strings.HasPrefix(line, "data:") {
			continue
		}
		raw := strings.TrimSpace(line[len("data:"):])
		if raw == "" {
			continue
		}
		var ev map[string]any
		if err := json.Unmarshal([]byte(raw), &ev); err != nil {
			continue
		}
		switch ev["type"].(string) {
		case "delta":
			if s, ok := ev["text"].(string); ok && s != "" {
				full.WriteString(s)
				onToken(s) // плавный вывод токен за токеном
				time.Sleep(6 * time.Millisecond)
			}
		case "done":
			if s, ok := ev["text"].(string); ok && s != "" && full.Len() == 0 {
				onToken(s)
			}
		case "error":
			if s, ok := ev["message"].(string); ok {
				onToken("Ошибка ядра: " + s)
			}
		}
	}
}
