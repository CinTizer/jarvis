// Jarvis PC — Windows-нативное GUI приложение (Go + winc, БЕЗ CGO).
//
// Отдельная Windows-часть Джарвиса. Не Android, не Flutter, не .NET.
// Кросс-компилируется ИЗ LINUX в самодостаточный JarvisPC.exe
// (GOOS=windows GOARCH=amd64 CGO_ENABLED=0). Ничего не нужно на Windows,
// кроме самого .exe. Обычный дизайн + плавный потоковый вывод ответа.
//
// Сервер по умолчанию: https://ctos.tail0b8358.ts.net (Tailscale Funnel → jarvis-api :8766).
// Переопределить: set JARVIS_SERVER=http://192.168.0.14:8766 ; JARVIS_API_TOKEN=...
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
	server  = serverURL()
	client  = &http.Client{Timeout: 180 * time.Second}
	outMu   sync.Mutex
	streaming bool
)

func main() {
	window := winc.NewForm(nil)
	window.SetSize(960, 700)
	window.SetText("J.A.R.V.I.S. PC — Windows")

	// --- шапка ---
	header := winc.NewLabel(window)
	header.SetText("  J.A.R.V.I.S. PC   ·   Windows   ·   Go + winc")
	header.SetPos(10, 10)
	header.SetSize(920, 22)

	status := winc.NewLabel(window)
	status.SetText("Сервер: " + server)
	status.SetPos(10, 36)
	status.SetSize(920, 20)

	// --- область диалога (читать можно, вводить нельзя) ---
	output := winc.NewMultiEdit(window)
	output.SetPos(10, 62)
	output.SetSize(930, 520)
	output.SetReadOnly(true)
	output.SetText("Джарвис готов. Пишите внизу и нажимайте «Отправить».\n\n")

	// --- поле ввода + кнопка ---
	input := winc.NewEdit(window)
	input.SetPos(10, 596)
	input.SetSize(790, 26)

	send := winc.NewPushButton(window)
	send.SetText("Отправить")
	send.SetPos(810, 594)
	send.SetSize(130, 30)

	// --- статус-строка ---
	state := winc.NewLabel(window)
	state.SetText("Ctrl+Enter — отправить · exit — выход")
	state.SetPos(10, 632)
	state.SetSize(920, 20)

	appendText := func(s string) {
		outMu.Lock()
		defer outMu.Unlock()
		cur := output.Text()
		output.SetText(cur + s)
		// плавный потоковый вывод: скролл к концу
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
		setState("Джарвис думает…")
		appendText("Вы: " + text + "\n\nJarvis: ")

		go func(msg string) {
			answer := chatStream(msg, appendText)
			appendText("\n\n")
			_ = answer
			streaming = false
			setState("Готов. Ctrl+Enter — отправить.")
		}(text)
	}

	send.OnClick().Bind(func(e *winc.Event) { sendMessage() })

	// первичная проверка связи
	go func() {
		if model, ok := health(server); ok {
			setState("В сети · model=" + model)
		} else {
			setState("Нет связи с сервером: " + server)
		}
	}()

	window.Center()
	window.Show()
	window.OnClose().Bind(func(arg *winc.Event) { winc.Exit() })

	winc.RunMainLoop()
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
func chatStream(message string, onToken func(string)) string {
	payload, _ := json.Marshal(map[string]any{
		"message":     message,
		"history":     []any{},
		"temperature": 0.7,
	})
	req, err := http.NewRequest(http.MethodPost, server+"/api/chat", bytes.NewReader(payload))
	if err != nil {
		onToken("Ошибка запроса: " + err.Error())
		return ""
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "text/event-stream")
	if token := strings.TrimSpace(os.Getenv("JARVIS_API_TOKEN")); token != "" {
		req.Header.Set("X-API-Key", token)
	}

	resp, err := client.Do(req)
	if err != nil {
		onToken("Не удалось связаться с сервером: " + err.Error())
		return ""
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		b, _ := io.ReadAll(io.LimitReader(resp.Body, 8192))
		onToken(fmt.Sprintf("Сервер ответил %d: %s", resp.StatusCode, strings.TrimSpace(string(b))))
		return ""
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
				time.Sleep(8 * time.Millisecond)
			}
		case "done":
			if s, ok := ev["text"].(string); ok && s != "" && s != full.String() {
				if full.Len() == 0 {
					onToken(s)
					full.WriteString(s)
				}
			}
		case "error":
			if s, ok := ev["message"].(string); ok {
				onToken("Ошибка ядра: " + s)
			}
		}
	}
	return strings.TrimSpace(full.String())
}
