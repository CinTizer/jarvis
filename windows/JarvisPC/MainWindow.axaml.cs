using System;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Threading;

namespace JarvisPC;

public partial class MainWindow : Window
{
    private const string DefaultServer = "https://ctos.tail0b8358.ts.net";

    private readonly string _server;
    private readonly string? _apiToken;
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(180) };
    private bool _streaming;

    public MainWindow()
    {
        InitializeComponent();

        _server = (Environment.GetEnvironmentVariable("JARVIS_SERVER")?.Trim() ?? DefaultServer).TrimEnd('/');
        _apiToken = Environment.GetEnvironmentVariable("JARVIS_API_TOKEN")?.Trim();

        Send.Click += OnSendClick;
        Clear.Click += (_, _) => { Output.Text = Welcome(); SetState("Диалог очищен."); };
        Input.KeyDown += OnInputKeyDown;

        Output.Text = Welcome();
        Opened += async (_, _) => await CheckHealth();
    }

    private static string Welcome() =>
        "J.A.R.V.I.S. PC — Windows\n" +
        "────────────────────────────────────────────────────────\n\n" +
        "Готов. Один общий сервер, плавный вывод ответа.\n" +
        "Пишите внизу. `exit` / `выход` — выйти.\n";

    private void OnInputKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter || e.Key == Key.Return)
        {
            e.Handled = true;
            _ = SendMessage();
        }
    }

    private async void OnSendClick(object? sender, RoutedEventArgs e) => await SendMessage();

    private async Task SendMessage()
    {
        var text = Input.Text?.Trim() ?? "";
        if (text.Length == 0 || _streaming) return;

        if (text.Equals("exit", StringComparison.OrdinalIgnoreCase) ||
            text.Equals("выход", StringComparison.OrdinalIgnoreCase))
        {
            Close();
            return;
        }

        Input.Text = "";
        _streaming = true;
        SetState("● Джарвис думает…");
        AppendText($"\n\nВы\n{text}\n\nJarvis\n");

        try
        {
            await ChatStream(text);
            AppendText("\n");
            SetState("✓ Готов. Enter — отправить · exit — выход");
        }
        catch (Exception ex)
        {
            AppendText("Ошибка: " + ex.Message);
            SetState("Ошибка. Проверьте связь с сервером.");
        }
        finally { _streaming = false; }
    }

    private async Task CheckHealth()
    {
        try
        {
            var json = await Http.GetStringAsync(_server + "/api/health");
            using var doc = JsonDocument.Parse(json);
            var model = doc.RootElement.TryGetProperty("model", out var m) ? m.GetString() : null;
            StatusText.Text = "● В сети" + (model != null ? " · " + model : "");
        }
        catch { StatusText.Text = "○ Нет связи с сервером"; }
    }

    // Плавный потоковый вывод /api/chat (SSE)
    private async Task ChatStream(string message)
    {
        var payload = JsonSerializer.Serialize(new
        {
            message,
            history = Array.Empty<object>(),
            temperature = 0.7,
        });

        using var request = new HttpRequestMessage(HttpMethod.Post, _server + "/api/chat")
        {
            Content = new StringContent(payload, Encoding.UTF8, "application/json"),
        };
        request.Headers.TryAddWithoutValidation("Accept", "text/event-stream");
        if (!string.IsNullOrEmpty(_apiToken))
            request.Headers.TryAddWithoutValidation("X-API-Key", _apiToken);

        using var response = await Http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead);
        response.EnsureSuccessStatusCode();

        await using var stream = await response.Content.ReadAsStreamAsync();
        using var reader = new System.IO.StreamReader(stream);

        var sawText = false;
        while (await reader.ReadLineAsync() is { } line)
        {
            if (!line.StartsWith("data:", StringComparison.Ordinal)) continue;
            var raw = line["data:".Length..].Trim();
            if (raw.Length == 0) continue;

            JsonDocument doc;
            try { doc = JsonDocument.Parse(raw); }
            catch { continue; }

            using (doc)
            {
                var type = doc.RootElement.TryGetProperty("type", out var t) ? t.GetString() : null;
                switch (type)
                {
                    case "delta":
                        var piece = doc.RootElement.TryGetProperty("text", out var d) ? d.GetString() : null;
                        if (!string.IsNullOrEmpty(piece)) { sawText = true; AppendText(piece); await Task.Delay(4); }
                        break;
                    case "done":
                        var full = doc.RootElement.TryGetProperty("text", out var f) ? f.GetString() : null;
                        if (!sawText && !string.IsNullOrEmpty(full)) AppendText(full);
                        break;
                    case "error":
                        var err = doc.RootElement.TryGetProperty("message", out var m) ? m.GetString() : null;
                        AppendText("Ошибка ядра: " + err);
                        break;
                }
            }
        }
    }

    private void AppendText(string s) => Dispatcher.UIThread.Post(() =>
    {
        Output.Text += s;
        Output.CaretIndex = Output.Text?.Length ?? 0;
    });

    private void SetState(string s) => Dispatcher.UIThread.Post(() => State.Text = s);
}
