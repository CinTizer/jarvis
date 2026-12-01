import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/app_settings.dart';
import '../settings/settings_store.dart';
import 'profile.dart';

/// Хранилище профилей Джарвиса.
///
/// При первом запуске создаётся **администратор** ([kAdminProfile]) с доступом
/// к серверу, сводке состояния, времени, погоде и почте. Активный профиль
/// применяет свои [AppSettings] к [SettingsStore].
class ProfileStore extends ChangeNotifier {
  ProfileStore({required this.settingsStore});

  final SettingsStore settingsStore;

  static const _profilesKey = 'jarvis.profiles.v1';
  static const _activeKey = 'jarvis.profile.active';

  final List<Profile> _profiles = [];
  String _activeId = kAdminProfile.id;
  bool _loaded = false;

  List<Profile> get profiles => List.unmodifiable(_profiles);
  bool get loaded => _loaded;
  String get activeId => _activeId;

  Profile get active => _profiles.firstWhere(
        (p) => p.id == _activeId,
        orElse: () => _profiles.isNotEmpty ? _profiles.first : kAdminProfile,
      );

  bool get isAdmin => active.isAdmin;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profilesKey);
    if (raw != null) {
      try {
        _profiles
          ..clear()
          ..addAll(decodeProfiles(raw));
      } catch (_) {
        _profiles.clear();
      }
    }
    // Создаём админа, если его нет.
    if (!_profiles.any((p) => p.id == kAdminProfile.id)) {
      _profiles.insert(0, kAdminProfile);
    }
    _activeId = prefs.getString(_activeKey) ?? kAdminProfile.id;
    if (!_profiles.any((p) => p.id == _activeId)) {
      _activeId = _profiles.first.id;
    }
    _loaded = true;
    await _applyActive();
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profilesKey, encodeProfiles(_profiles));
    await prefs.setString(_activeKey, _activeId);
  }

  Future<void> _applyActive() async {
    await settingsStore.update(active.settings);
  }

  Future<void> selectProfile(String id) async {
    if (!_profiles.any((p) => p.id == id)) return;
    _activeId = id;
    await _applyActive();
    await _save();
    notifyListeners();
  }

  Future<Profile> createProfile({
    required String name,
    ProfileRole role = ProfileRole.user,
    AppSettings settings = const AppSettings(),
  }) async {
    final profile = Profile(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'Профиль' : name.trim(),
      role: role,
      settings: settings,
    );
    _profiles.add(profile);
    await _save();
    notifyListeners();
    return profile;
  }

  Future<void> updateProfile(Profile profile) async {
    final index = _profiles.indexWhere((p) => p.id == profile.id);
    if (index < 0) return;
    _profiles[index] = profile;
    if (_activeId == profile.id) {
      await _applyActive();
    }
    await _save();
    notifyListeners();
  }

  Future<void> renameProfile(String id, String name) async {
    final index = _profiles.indexWhere((p) => p.id == id);
    if (index < 0) return;
    _profiles[index] = _profiles[index].copyWith(name: name.trim());
    await _save();
    notifyListeners();
  }

  /// Удалить можно всех, кроме админа.
  Future<void> deleteProfile(String id) async {
    if (id == kAdminProfile.id) return;
    _profiles.removeWhere((p) => p.id == id);
    if (_activeId == id) {
      _activeId = kAdminProfile.id;
      await _applyActive();
    }
    await _save();
    notifyListeners();
  }

  /// Админ правит свой сервер/доступы — сохраняем в профиль.
  Future<void> updateActiveSettings(AppSettings next) async {
    final index = _profiles.indexWhere((p) => p.id == _activeId);
    if (index >= 0) {
      _profiles[index] = _profiles[index].copyWith(settings: next);
    }
    await settingsStore.update(next);
    await _save();
    notifyListeners();
  }
}
