import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../settings/app_settings.dart';
import 'server_resolver.dart';

class TtsVoice {
  const TtsVoice({required this.id, required this.label});

  final String id;
  final String label;
}

class TtsException implements Exception {
  TtsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TtsClient {
  TtsClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> _headers(AppSettings settings) {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (settings.apiToken.isNotEmpty) {
      headers['X-API-Key'] = settings.apiToken;
    }
    return headers;
  }

  Future<List<TtsVoice>> voices(AppSettings settings) async {
    try {
      final baseUrl = await ServerResolver.base(settings, client: _client);
      final response = await _client
          .get(
            Uri.parse('$baseUrl/api/tts/voices'),
            headers: _headers(settings),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw TtsException('Сервер вернул ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return (data['voices'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((item) => TtsVoice(
                id: item['id'] as String? ?? '',
                label: item['label'] as String? ?? item['id'] as String? ?? '',
              ))
          .where((voice) => voice.id.isNotEmpty)
          .toList();
    } catch (error) {
      throw TtsException('Не удалось получить голоса: $error');
    }
  }

  Future<Uint8List> synthesize(
    AppSettings settings, {
    required String text,
    required String voice,
    double rate = 1.0,
  }) async {
    late http.Response response;
    try {
      final baseUrl = await ServerResolver.base(settings, client: _client);
      response = await _client
          .post(
            Uri.parse('$baseUrl/api/tts'),
            headers: _headers(settings),
            body: jsonEncode({
              'text': text,
              'voice': voice,
              'rate': rate,
            }),
          )
          .timeout(const Duration(seconds: 45));
    } catch (error) {
      throw TtsException('Синтез речи недоступен: $error');
    }

    if (response.statusCode != 200) {
      throw TtsException('Сервер озвучки ответил ${response.statusCode}');
    }
    if (response.bodyBytes.isEmpty) {
      throw TtsException('Сервер озвучки вернул пустой ответ');
    }
    return response.bodyBytes;
  }

  void dispose() => _client.close();
}
