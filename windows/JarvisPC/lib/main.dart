/// J.A.R.V.I.S. для ПК (Windows).
///
/// Лёгкий клиент к уже работающему серверу `jarvis-api`. Использует тот же
/// официальный домен (Tailscale Funnel), что и мобильное приложение.
/// Голос/системный TTS Windows можно добавить позже; сейчас — чат + SSE.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String kServer =
    String.fromEnvironment('JARVIS_SERVER', defaultValue: 'https://ctos.tail0b8358.ts.net');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JarvisPcApp());
}

class JarvisPcApp extends StatelessWidget {
  const JarvisPcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'J.A.R.V.I.S. PC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF35E0FF),
        scaffoldBackgroundColor: const Color(0xFF05070C),
      ),
      home: const JarvisHome(),
    );
  }
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _messages = [];
  bool _sending = false;
  bool _online = false;
  String _model = '';

  @override
  void initState() {
    super.initState();
    _checkHealth();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _checkHealth() async {
    try {
      final r = await http.get(Uri.parse('$kServer/api/health')).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      setState(() {
        _online = r.statusCode == 200;
        _model = (data['model'] ?? '').toString();
      });
    } catch (_) {
      if (mounted) setState(() => _online = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    _input.clear();
    setState(() {
      _messages.add(_Msg(text, me: true));
      _messages.add(_Msg('', me: false));
      _sending = true;
    });
    _scrollToBottom();

    final request = http.Request('POST', Uri.parse('$kServer/api/chat'))
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'text/event-stream'
      ..body = jsonEncode({'message': text, 'history': const [], 'temperature': 0.7});

    try {
      final response = await http.Client().send(request);
      await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload.isEmpty) continue;
        Map<String, dynamic> data;
        try {
          data = jsonDecode(payload) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        if (!mounted) continue;
        setState(() {
          final last = _messages.last;
          if (data['type'] == 'delta') {
            last.text += (data['text'] ?? '').toString();
          } else if (data['type'] == 'done') {
            last.text = (data['text'] ?? last.text).toString();
          } else if (data['type'] == 'error') {
            last.text = 'Ошибка: ${data['message'] ?? ''}';
          }
        });
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) setState(() => _messages.last.text = 'Не удалось связаться с сервером: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('J.A.R.V.I.S. PC'),
        actions: [
          Row(children: [
            Icon(Icons.circle, size: 10, color: _online ? Colors.greenAccent : Colors.redAccent),
            const SizedBox(width: 8),
            Text(_online ? 'В сети${_model.isEmpty ? '' : ' · $_model'}' : 'Нет связи', style: const TextStyle(fontSize: 12)),
            const SizedBox(width: 12),
          ]),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length,
            itemBuilder: (context, i) {
              final m = _messages[i];
              return Align(
                alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: const BoxConstraints(maxWidth: 560),
                  decoration: BoxDecoration(
                    color: m.me ? const Color(0xFF0E6B80) : const Color(0xFF101C30),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(m.text, style: const TextStyle(fontSize: 15)),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(
                  hintText: 'Спросите Джарвиса…  (Enter — отправить)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              label: const Text('Отправить'),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Msg {
  _Msg(this.text, {required this.me});
  String text;
  final bool me;
}
