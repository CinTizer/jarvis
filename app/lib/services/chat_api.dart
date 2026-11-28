import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chat_message.dart';
import '../settings/app_settings.dart';
import 'server_resolver.dart';

class HealthInfo {
  const HealthInfo({
    required this.online,
    this.model,
    this.models = const [],
    this.error,
  });

  final bool online;
  final String? model;
  final List<String> models;
  final String? error;
}

class ChatEvent {
  const ChatEvent._({this.delta, this.doneText, this.error});

  final String? delta;
  final String? doneText;
  final String? error;

  factory ChatEvent.delta(String text) => ChatEvent._(delta: text);
  factory ChatEvent.done(String text) => ChatEvent._(doneText: text);
  factory ChatEvent.error(String message) => ChatEvent._(error: message);
}

class ChatApi {
  ChatApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<HealthInfo> health(AppSettings settings) async {
    try {
      final baseUrl = await ServerResolver.base(settings, client: _client);
      final response = await _client
          .get(Uri.parse('$baseUrl/api/health'))
          .timeout(const Duration(seconds: 6));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final models = (data['models'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      return HealthInfo(
        online: response.statusCode == 200 && data['ollama'] == true,
        model: data['model'] as String?,
        models: models,
        error: data['error'] as String?,
      );
    } catch (error) {
      return HealthInfo(online: false, error: error.toString());
    }
  }

  Stream<ChatEvent> chat({
    required AppSettings settings,
    required String message,
    required List<ChatMessage> history,
  }) async* {
    final baseUrl = await ServerResolver.base(settings, client: _client);
    final request = http.Request(
      'POST',
      Uri.parse('$baseUrl/api/chat'),
    );
    request.headers['Content-Type'] = 'application/json';
    request.headers['Accept'] = 'text/event-stream';
    if (settings.apiToken.isNotEmpty) {
      request.headers['X-API-Key'] = settings.apiToken;
    }
    request.body = jsonEncode({
      'message': message,
      'history': history
          .where((m) => !m.isError && m.text.trim().isNotEmpty)
          .map((m) => {'role': m.role.name, 'content': m.text})
          .toList(),
      'temperature': settings.temperature,
    });

    http.StreamedResponse response;
    try {
      response = await _client
          .send(request)
          .timeout(const Duration(seconds: 30));
    } catch (error) {
      ServerResolver.invalidate();
      yield ChatEvent.error('Не удалось связаться с сервером: $error');
      return;
    }

    if (response.statusCode != 200) {
      final body = await response.stream.bytesToString();
      var detail = body;
      try {
        detail = (jsonDecode(body) as Map<String, dynamic>)['detail']?.toString() ?? body;
      } catch (_) {
        // тело не JSON — оставляем как есть
      }
      yield ChatEvent.error('Сервер ответил ${response.statusCode}: $detail');
      return;
    }

    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    try {
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final payload = line.substring(5).trim();
        if (payload.isEmpty) continue;

        Map<String, dynamic> data;
        try {
          data = jsonDecode(payload) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }

        final type = data['type'];
        if (type == 'delta') {
          yield ChatEvent.delta(data['text'] as String? ?? '');
        } else if (type == 'done') {
          yield ChatEvent.done(data['text'] as String? ?? '');
        } else if (type == 'error') {
          yield ChatEvent.error(data['message'] as String? ?? 'Неизвестная ошибка');
        }
      }
    } catch (error) {
      yield ChatEvent.error('Поток прервался: $error');
    }
  }

  void dispose() => _client.close();
}
