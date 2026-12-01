import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../profiles/profile_store.dart';
import '../services/chat_api.dart';
import '../state/chat_controller.dart';

/// Админ-сводка: доступ к серверу, состоянию, времени, погоде, почте.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  HealthInfo? _health;
  bool _checking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final controller = context.read<ChatController>();
    final api = ChatApi();
    try {
      final info = await api.health(controller.settingsStore.settings);
      if (!mounted) return;
      setState(() {
        _health = info;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      api.dispose();
      if (mounted) setState(() => _checking = false);
    }
    await controller.refreshHealth();
  }

  Future<void> _ask(ChatController controller, String message) async {
    await controller.send(message);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChatController>();
    final profiles = context.watch<ProfileStore>();
    final settings = controller.settingsStore.settings;
    final h = _health;

    return Scaffold(
      appBar: AppBar(
        title: const Text('АДМИН', style: TextStyle(fontFamily: 'Orbitron', letterSpacing: 2)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _checking ? null : _check,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Профиль
          _section('ПРОФИЛЬ',
              child: Text(
                '${profiles.active.name} · ${profiles.active.isAdmin ? "администратор" : "пользователь"}',
                style: const TextStyle(fontSize: 16),
              )),

          // Сервер
          _section(
            'СЕРВЕР',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row('Адрес', settings.normalizedUrl),
                _row('Модель', h?.model ?? '—'),
                _row('Ollama', h == null ? '—' : (h.online ? 'в сети' : 'недоступно')),
                _row('Модели', h?.models.isEmpty ?? true ? '—' : h!.models.join(', ')),
                if (_error != null) _row('Ошибка', _error!),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _checking ? null : _check,
                    icon: _checking
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: Text(_checking ? 'Проверяю…' : 'Проверить связь'),
                  ),
                ),
              ],
            ),
          ),

          // Сводка о состоянии
          _section(
            'СВОДКА',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip('Готовность', h == null ? '…' : (h.online ? 'ок' : 'сбой')),
                _chip('Модель', h?.model ?? '—'),
                _chip('Озвучка', settings.ttsEnabled ? 'вкл' : 'выкл'),
                _chip('Голос', settings.voiceId),
                _chip('Профилей', '${profiles.profiles.length}'),
              ],
            ),
          ),

          // Доступы админа
          _section(
            'ДОСТУПЫ',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _tile(context, controller, '🕐 Время', 'Который час?', 'Время и дата'),
                _tile(context, controller, '🌤 Погода', 'Какая погода?', 'Погода'),
                _tile(context, controller, '✉️ Почта', 'Проверь почту', 'Непрочитанные письма'),
                const Divider(),
                const Text(
                  'Админ может менять адрес сервера, API-токен, модель, голос. '
                  'Токены и пароли на сервере, не в приложении.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8296B0)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, ChatController controller, String emoji, String message, String label) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Text(emoji, style: const TextStyle(fontSize: 18)),
      title: Text(label, style: const TextStyle(fontSize: 15)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFF8296B0)),
      onTap: () => _ask(controller, message),
    );
  }

  Widget _section(String title, {required Widget child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF0A1220),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF35E0FF).withValues(alpha: 0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontFamily: 'Orbitron', fontSize: 11, letterSpacing: 2, color: Color(0xFF35E0FF))),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 90, child: Text(k, style: const TextStyle(fontSize: 12, color: Color(0xFF8296B0)))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
        ]),
      );

  Widget _chip(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF101C30),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF35E0FF).withValues(alpha: 0.15)),
        ),
        child: Text('$label: $value', style: const TextStyle(fontSize: 11, color: Color(0xFF8296B0))),
      );
}
