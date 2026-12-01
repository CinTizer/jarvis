import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../services/tts_client.dart';
import '../services/update_service.dart';
import '../settings/app_settings.dart';
import '../profiles/profile_store.dart';
import '../screens/admin_screen.dart';
import '../state/chat_controller.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;
  late double _temperature;
  late bool _ttsEnabled;
  late String _voiceEngine;
  late String _voiceId;
  late double _speechRate;
  late String _localeId;

  List<TtsVoice> _voices = const [
    TtsVoice(id: 'gtts:ru', label: 'Google · русский'),
    TtsVoice(id: 'edge:ru-RU-DmitryNeural', label: 'Дмитрий · нейро'),
    TtsVoice(id: 'edge:ru-RU-SvetlanaNeural', label: 'Светлана · нейро'),
  ];
  bool _voiceLoadFailed = false;

  bool _testing = false;
  String? _testResult;
  bool _testOk = false;
  bool _checkingUpdate = false;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    final settings = context.read<ChatController>().settingsStore.settings;
    _urlController = TextEditingController(text: settings.serverUrl);
    _tokenController = TextEditingController(text: settings.apiToken);
    _temperature = settings.temperature;
    _ttsEnabled = settings.ttsEnabled;
    _voiceEngine = settings.voiceEngine;
    _voiceId = settings.voiceId;
    _speechRate = settings.speechRate;
    _localeId = settings.localeId;
    _loadVoices();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _appVersion = '${info.version} (${info.buildNumber})');
  }

  Future<void> _checkUpdates() async {
    setState(() => _checkingUpdate = true);
    final settings = context.read<ChatController>().settingsStore.settings;
    final service = UpdateService();
    final info = await service.check(settings, ignoreSkip: true);
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('У вас последняя версия.')),
      );
      return;
    }

    final accepted = await showUpdateDialog(
      context,
      info: info,
      service: service,
    );
    if (!accepted || !mounted) return;

    final opened = await service.openDownload(info);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Не удалось открыть браузер. Ссылка: ${info.url}')),
    );
  }

  Future<void> _loadVoices() async {
    final settings = context.read<ChatController>().settingsStore.settings;
    final client = TtsClient();
    try {
      final voices = await client.voices(settings);
      if (!mounted) return;
      if (voices.isNotEmpty) {
        setState(() {
          _voices = voices;
          _voiceLoadFailed = false;
          if (!_voices.any((voice) => voice.id == _voiceId)) {
            _voiceId = voices.first.id;
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _voiceLoadFailed = true);
    } finally {
      client.dispose();
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _save({bool notify = true}) async {
    final controller = context.read<ChatController>();
    await controller.settingsStore.update(
      controller.settingsStore.settings.copyWith(
        serverUrl: _urlController.text.trim(),
        apiToken: _tokenController.text.trim(),
        temperature: _temperature,
        ttsEnabled: _ttsEnabled,
        voiceEngine: _voiceEngine,
        voiceId: _voiceId,
        speechRate: _speechRate,
        localeId: _localeId,
      ),
    );
    if (notify && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Настройки сохранены, сэр.')),
      );
    }
  }

  Future<void> _testConnection() async {
    await _save(notify: false);
    if (!mounted) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });

    final controller = context.read<ChatController>();
    await controller.refreshHealth();
    final health = controller.health;

    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = health?.online ?? false;
      if (_testOk) {
        final models = health!.models.join(', ');
        _testResult = 'Связь установлена.\nМодель: ${health.model ?? '—'}\n'
            'Доступные модели: ${models.isEmpty ? '—' : models}';
      } else {
        _testResult = 'Связь не установлена.\n${health?.error ?? 'Проверьте адрес и сеть.'}';
      }
    });
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF101C30),
        title: const Text('Удалить историю?'),
        content: const Text(
          'Все сообщения будут удалены. Это действие нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF6B7A)),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<ChatController>().clearConversation();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('История очищена.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'НАСТРОЙКИ',
          style: TextStyle(
            fontFamily: 'Orbitron',
            fontSize: 15,
            letterSpacing: 3,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await _save();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text(
              'СОХРАНИТЬ',
              style: TextStyle(letterSpacing: 1.2, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _sectionTitle('СЕРВЕР'),
          _card(
            children: [
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Адрес API',
                  hintText: 'http://192.168.0.14:8765',
                  prefixIcon: Icon(Icons.dns_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tokenController,
                autocorrect: false,
                obscureText: false,
                decoration: const InputDecoration(
                  labelText: 'API-токен (необязательно)',
                  hintText: 'оставьте пустым, если не задан',
                  prefixIcon: Icon(Icons.key_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Телефон и компьютер должны быть в одной Wi-Fi сети. '
                'Сервер запускается командой «docker compose up -d» '
                'в папке проекта.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: Color(0xFF8296B0),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _testing ? null : _testConnection,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.wifi_tethering_rounded, size: 18),
                  label: Text(_testing ? 'Проверяю…' : 'Проверить соединение'),
                ),
              ),
              if (_testResult != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (_testOk ? const Color(0xFF4BE3A3) : const Color(0xFFFF6B7A))
                        .withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (_testOk ? const Color(0xFF4BE3A3) : const Color(0xFFFF6B7A))
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _testResult!,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: _testOk
                          ? const Color(0xFF4BE3A3)
                          : const Color(0xFFFF6B7A),
                    ),
                  ),
                ),
              ],
            ],
          ),
          _sectionTitle('ХАРАКТЕР'),
          _card(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Креативность',
                      style: TextStyle(fontSize: 15),
                    ),
                  ),
                  Text(
                    _temperature.toStringAsFixed(1),
                    style: const TextStyle(
                      fontFamily: 'Orbitron',
                      fontSize: 12,
                      color: Color(0xFF35E0FF),
                    ),
                  ),
                ],
              ),
              Slider(
                value: _temperature,
                min: 0.1,
                max: 1.2,
                divisions: 11,
                label: _temperature.toStringAsFixed(1),
                onChanged: (value) => setState(() => _temperature = value),
              ),
              const Text(
                'Ниже — точнее и сдержаннее, выше — свободнее и образнее.',
                style: TextStyle(fontSize: 12, color: Color(0xFF8296B0)),
              ),
            ],
          ),
          _sectionTitle('ГОЛОС'),
          _card(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Озвучивать ответы'),
                subtitle: const Text(
                  'Джарвис будет читать ответы вслух',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8296B0)),
                ),
                value: _ttsEnabled,
                activeThumbColor: const Color(0xFF35E0FF),
                onChanged: (value) => setState(() => _ttsEnabled = value),
              ),
              const Divider(),
              DropdownButtonFormField<String>(
                initialValue: _voiceEngine,
                decoration: const InputDecoration(
                  labelText: 'Движок озвучки',
                  prefixIcon: Icon(Icons.record_voice_over_outlined, size: 20),
                ),
                items: const [
                  DropdownMenuItem(
                    value: kEngineServer,
                    child: Text('Нейроголос (ПК)'),
                  ),
                  DropdownMenuItem(
                    value: kEngineDevice,
                    child: Text('Системный Android'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _voiceEngine = value);
                },
              ),
              if (_voiceEngine == kEngineServer) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _voices.any((voice) => voice.id == _voiceId)
                      ? _voiceId
                      : _voices.first.id,
                  decoration: const InputDecoration(
                    labelText: 'Голос',
                    prefixIcon: Icon(Icons.graphic_eq_rounded, size: 20),
                  ),
                  items: _voices
                      .map(
                        (voice) => DropdownMenuItem(
                          value: voice.id,
                          child: Text(voice.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _voiceId = value);
                  },
                ),
                if (_voiceLoadFailed) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Список голосов не загрузился — проверьте соединение. '
                    'Будут доступны голоса по умолчанию.',
                    style: TextStyle(fontSize: 11, color: Color(0xFFFFC857)),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Голос синтезируется на вашем ПК (Piper) и передаётся на '
                  'телефон. Если ПК недоступен, приложение само переключится '
                  'на системный голос Android.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Color(0xFF8296B0),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text('Скорость речи', style: TextStyle(fontSize: 15)),
                  ),
                  Text(
                    '${(_speechRate * 100).round()}%',
                    style: const TextStyle(
                      fontFamily: 'Orbitron',
                      fontSize: 12,
                      color: Color(0xFF35E0FF),
                    ),
                  ),
                ],
              ),
              Slider(
                value: _speechRate,
                min: 0.6,
                max: 1.4,
                divisions: 8,
                label: '${(_speechRate * 100).round()}%',
                onChanged: (value) => setState(() => _speechRate = value),
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _localeId,
                      decoration: const InputDecoration(
                        labelText: 'Язык распознавания',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'ru_RU', child: Text('Русский')),
                        DropdownMenuItem(value: 'en_US', child: Text('English (US)')),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _localeId = value);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    tooltip: 'Проверить голос',
                    onPressed: () async {
                      await _save(notify: false);
                      if (!context.mounted) return;
                      await context.read<ChatController>().testVoice();
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                  ),
                ],
              ),
            ],
          ),

          _sectionTitle('ПРОФИЛИ'),
          Consumer<ProfileStore>(
            builder: (context, profiles, _) {
              return _card(
                children: [
                  ...profiles.profiles.map((profile) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          profile.isAdmin ? Icons.shield_rounded : Icons.person_rounded,
                          color: profile.isAdmin ? const Color(0xFFFFC857) : const Color(0xFF35E0FF),
                        ),
                        title: Text(profile.name),
                        subtitle: Text(profile.isAdmin ? 'администратор' : 'пользователь',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF8296B0))),
                        trailing: profile.id == profiles.activeId
                            ? const Icon(Icons.check_circle_rounded, color: Color(0xFF4BE3A3))
                            : const Icon(Icons.circle_outlined, color: Color(0xFF8296B0)),
                        onTap: () => profiles.selectProfile(profile.id),
                      )),
                  const Divider(),
                  FilledButton.icon(
                    onPressed: () async {
                      await profiles.createProfile(name: 'Пользователь');
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Новый профиль'),
                  ),
                  if (profiles.isAdmin) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const AdminScreen()),
                        ),
                        icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
                        label: const Text('Админ-сводка'),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          _sectionTitle('ПРИЛОЖЕНИЕ'),
          _card(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.system_update_rounded,
                    color: Color(0xFF35E0FF)),
                title: const Text('Проверить обновления'),
                subtitle: Text(
                  _appVersion.isEmpty
                      ? 'Текущая версия: …'
                      : 'Текущая версия: v$_appVersion',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF8296B0)),
                ),
                trailing: _checkingUpdate
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded,
                        color: Color(0xFF8296B0)),
                onTap: _checkingUpdate ? null : _checkUpdates,
              ),
            ],
          ),
          _sectionTitle('ДАННЫЕ'),
          _card(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Color(0xFFFF6B7A)),
                title: const Text('Очистить историю'),
                subtitle: const Text(
                  'Удалить все сообщения с этого устройства',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8296B0)),
                ),
                onTap: _clearHistory,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text(
              'J.A.R.V.I.S. Mobile · v1.2.10',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1,
                color: Color(0xFF8296B0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Orbitron',
          fontSize: 10,
          letterSpacing: 3,
          color: Color(0xFF35E0FF),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _card({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1220),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF35E0FF).withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
