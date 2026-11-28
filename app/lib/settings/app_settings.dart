/// Официальный домен сервера: Cloudflare quick Tunnel — работает из любой сети,
/// шифрование — Cloudflare/WARP.
const String kDefaultServerUrl = 'https://monroe-sagem-content-expenditure.trycloudflare.com';

/// Tailscale-адрес — резерв, если туннель Cloudflare недоступен.
const String kTailscaleServerUrl = 'http://ctos.tail0b8358.ts.net:8766';

/// Домашний домен: работает в локальной сети без VPN.
const String kLanServerUrl = 'http://jarvis.192-168-0-14.sslip.io:8766';

/// Резервный адрес по IP — если внешний DNS недоступен.
const String kIpServerUrl = 'http://192.168.0.14:8766';

/// 'server' — нейроголос Piper на ПК, 'device' — системный Android TTS.
const String kEngineServer = 'server';
const String kEngineDevice = 'device';

class AppSettings {
  const AppSettings({
    this.serverUrl = kDefaultServerUrl,
    this.apiToken = '',
    this.temperature = 0.7,
    this.ttsEnabled = true,
    this.voiceEngine = kEngineServer,
    this.voiceId = 'gtts:ru',
    this.speechRate = 1.0,
    this.localeId = 'ru_RU',
  });

  final String serverUrl;
  final String apiToken;
  final double temperature;
  final bool ttsEnabled;
  final String voiceEngine;
  final String voiceId;
  final double speechRate;
  final String localeId;

  bool get useServerVoice => voiceEngine == kEngineServer;

  String get normalizedUrl {
    var url = serverUrl.trim();
    if (url.isEmpty) return kDefaultServerUrl;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  AppSettings copyWith({
    String? serverUrl,
    String? apiToken,
    double? temperature,
    bool? ttsEnabled,
    String? voiceEngine,
    String? voiceId,
    double? speechRate,
    String? localeId,
  }) {
    return AppSettings(
      serverUrl: serverUrl ?? this.serverUrl,
      apiToken: apiToken ?? this.apiToken,
      temperature: temperature ?? this.temperature,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      voiceEngine: voiceEngine ?? this.voiceEngine,
      voiceId: voiceId ?? this.voiceId,
      speechRate: speechRate ?? this.speechRate,
      localeId: localeId ?? this.localeId,
    );
  }

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'apiToken': apiToken,
        'temperature': temperature,
        'ttsEnabled': ttsEnabled,
        'voiceEngine': voiceEngine,
        'voiceId': voiceId,
        'speechRate': speechRate,
        'localeId': localeId,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      serverUrl: json['serverUrl'] as String? ?? kDefaultServerUrl,
      apiToken: json['apiToken'] as String? ?? '',
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
      ttsEnabled: json['ttsEnabled'] as bool? ?? true,
      voiceEngine: json['voiceEngine'] as String? ?? kEngineServer,
      voiceId: json['voiceId'] as String? ?? 'gtts:ru',
      speechRate: (json['speechRate'] as num?)?.toDouble() ?? 1.0,
      localeId: json['localeId'] as String? ?? 'ru_RU',
    );
  }
}
