import 'dart:async';

import 'package:http/http.dart' as http;

import '../settings/app_settings.dart';

/// Выбирает рабочий адрес сервера: сначала заданный в настройках (домен
/// Tailscale), затем локальный домен, затем прямой IP.
///
/// Это нужно, чтобы приложение одинаково работало и дома, и через интернет:
/// если Tailscale на телефоне выключен, оно само переключится на адрес
/// в локальной сети.
class ServerResolver {
  static String? _active;
  static String? _key;

  static Future<String> base(
    AppSettings settings, {
    http.Client? client,
  }) async {
    final preferred = settings.normalizedUrl;
    if (_active != null && _key == preferred) return _active!;

    final candidates = <String>[
      preferred,
      kTailscaleServerUrl,
      kLanServerUrl,
      kIpServerUrl,
    ];
    final seen = <String>{};
    final probe = client ?? http.Client();
    try {
      for (final url in candidates) {
        if (!seen.add(url)) continue;
        try {
          final response = await probe
              .get(Uri.parse('$url/api/health'))
              .timeout(const Duration(seconds: 3));
          if (response.statusCode == 200) {
            _active = url;
            _key = preferred;
            return url;
          }
        } catch (_) {
          // пробуем следующий адрес
        }
      }
    } finally {
      if (client == null) probe.close();
    }

    _active = null;
    _key = preferred;
    return preferred;
  }

  static void invalidate() {
    _active = null;
    _key = null;
  }
}
