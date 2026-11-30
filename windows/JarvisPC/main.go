// Jarvis PC — Windows-native (Go, без CGO, собирается из Linux в .exe).
//
// Отдельная часть Джарвиса для Windows поверх того же сервера `jarvis-api`.
// Не Android, не Flutter, не .NET — автономный Windows-бинарник.
//
// Сервер по умолчанию: https://ctos.tail0b8358.ts.net (Tailscale Funnel).
// Переопределить переменной окружения JARVIS_SERVER, например:
//   set JARVIS_SERVER=http://192.168.0.14:8766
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
	"time"
)

const defaultServer = "https://ctos.tail0b8358.ts.net"

func serverURL() string {
	if v := strings.TrimSpace(os.Getenv("JARVIS_SERVER")); v != "" {
		return strings.TrimRight(v, "/")
	}
	return defaultServer
}

var client = &http.Client{Timeout: 180 * time.Second}

func main() {
	server := serverURL()
	fmt.Println("J.A.R.V.I.S. PC — Windows (Go)")
	fmt.Println("Сервер:", server)
	printHealth(server)
	fmt.Println("Пишите вопросы. `exit` / `выход` — выйти.")
	fmt.Println(strings.Repeat("-", 50))

	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 1024*1024), 1024*1024)
	for {
		fmt.Print("\nВы: ")
		if !scanner.Scan() {
			break
		}
		text := strings.TrimSpace(scanner.Text())
		if text == "" {
			continue
		}
		if strings.EqualFold(text, "exit") || strings.EqualFold(text, "выход") || strings.EqualFold(text, "quit") {
			break
		}
		answer := chat(server, text)
		fmt.Println("\nJarvis:", answer)
	}
	fmt.Println("До свидания, сэр.")
}

func printHealth(server string) {
	resp, err := client.Get(server + "/api/health")
	if err != nil {
		fmt.Println("Статус: НЕТ СВЯЗИ:", err)
		return
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	var data map[string]any
	_ = json.Unmarshal(body, &data)
	model, _ := data["model"].(string)
	fmt.Printf("Статус: HTTP %d, model=%s\n", resp.StatusCode, model)
}

// chat отправляет сообщение на /api/chat (SSE) и возвращает итоговый ответ.
func chat(server, message string) string {
	payload, _ := json.Marshal(map[string]any{
		"message":     message,
		"history":     []any{},
		"temperature": 0.7,
	})
	req, err := http.NewRequest(http.MethodPost, server+"/api/chat", bytes.NewReader(payload))
	if err != nil {
		return "Ошибка запроса: " + err.Error()
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "text/event-stream")
	if token := strings.TrimSpace(os.Getenv("JARVIS_API_TOKEN")); token != "" {
		req.Header.Set("X-API-Key", token)
	}

	resp, err := client.Do(req)
	if err != nil {
		return "Не удалось связаться с сервером: " + err.Error()
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 8192))
		return fmt.Sprintf("Сервер ответил %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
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
			if s, ok := ev["text"].(string); ok {
				full.WriteString(s)
			}
		case "done":
			if s, ok := ev["text"].(string); ok && s != "" {
				return s
			}
			return strings.TrimSpace(full.String())
		case "error":
			if s, ok := ev["message"].(string); ok {
				return "Ошибка ядра: " + s
			}
			return "Ошибка ядра"
		}
	}
	if err := scanner.Err(); err != nil {
		return "Поток прервался: " + err.Error()
	}
	answer := strings.TrimSpace(full.String())
	if answer == "" {
		return "Пустой ответ"
	}
	return answer
}
