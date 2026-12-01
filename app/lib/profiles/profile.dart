import 'dart:convert';

import '../settings/app_settings.dart';

/// Роль профиля. Админ имеет доступ к серверу, сводке состояния,
/// времени, погоде и почте.
enum ProfileRole { admin, user }

/// Пользовательский профиль Джарвиса. Хранит свой [AppSettings].
class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.role = ProfileRole.user,
    this.settings = const AppSettings(),
  });

  final String id;
  final String name;
  final ProfileRole role;
  final AppSettings settings;

  bool get isAdmin => role == ProfileRole.admin;

  Profile copyWith({
    String? id,
    String? name,
    ProfileRole? role,
    AppSettings? settings,
  }) {
    return Profile(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      settings: settings ?? this.settings,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.name,
        'settings': settings.toJson(),
      };

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      role: (json['role'] == 'admin') ? ProfileRole.admin : ProfileRole.user,
      settings: AppSettings.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

/// Первый профиль, который создаётся автоматически: **администратор**.
const kAdminProfile = Profile(
  id: 'admin',
  name: 'Администратор',
  role: ProfileRole.admin,
);

String encodeProfiles(List<Profile> profiles) =>
    jsonEncode(profiles.map((p) => p.toJson()).toList());

List<Profile> decodeProfiles(String raw) {
  final list = jsonDecode(raw) as List<dynamic>;
  return list
      .whereType<Map<String, dynamic>>()
      .map(Profile.fromJson)
      .where((p) => p.id.isNotEmpty)
      .toList();
}
