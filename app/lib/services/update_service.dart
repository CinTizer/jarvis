import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../settings/app_settings.dart';
import 'server_resolver.dart';

/// Сведения о новой версии APK, которую раздаёт сам сервер Джарвиса.
class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    required this.url,
    this.notes = '',
  });

  final String versionName;
  final int versionCode;
  final String url;
  final String notes;
}

class UpdateService {
  static const _skipKey = 'jarvis.update.skip';

  /// Возвращает описание обновления, если на сервере лежит версия новее текущей.
  /// Любые сетевые и разборные ошибки молча игнорируются: обновление не должно
  /// мешать запуску приложения.
  Future<UpdateInfo?> check(AppSettings settings, {bool ignoreSkip = false}) async {
    try {
      final baseUrl = await ServerResolver.base(settings);
      final response = await http
          .get(Uri.parse('$baseUrl/api/version'))
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final remoteCode = (data['versionCode'] as num?)?.toInt() ?? 0;
      if (remoteCode <= 0) return null;

      final package = await PackageInfo.fromPlatform();
      final currentCode = int.tryParse(package.buildNumber) ?? 0;
      if (remoteCode <= currentCode) return null;

      final prefs = await SharedPreferences.getInstance();
      if (!ignoreSkip && prefs.getInt(_skipKey) == remoteCode) return null;

      final rawUrl = (data['url'] as String?)?.trim();
      final url = (rawUrl == null || rawUrl.isEmpty)
          ? '$baseUrl/apk'
          : (rawUrl.startsWith('http')
              ? rawUrl
              : '$baseUrl$rawUrl');

      return UpdateInfo(
        versionName: data['versionName']?.toString() ?? remoteCode.toString(),
        versionCode: remoteCode,
        url: url,
        notes: data['notes']?.toString() ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Запоминает версию, которую пользователь попросил больше не предлагать.
  Future<void> skip(int versionCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_skipKey, versionCode);
  }

  /// Открывает прямую ссылку на APK в браузере телефона.
  Future<bool> openDownload(UpdateInfo info) async {
    final uri = Uri.tryParse(info.url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
