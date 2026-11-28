import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/chat_controller.dart';
import '../state/conversation_store.dart';
import '../services/update_service.dart';
import '../theme.dart';
import '../widgets/jarvis_orb.dart';
import '../widgets/message_bubble.dart';
import '../widgets/update_dialog.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _updateService = UpdateService();
  int _lastMessageCount = 0;
  int _lastTextLength = 0;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onTextChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ChatController>().init();
      _checkForUpdates();
    });
  }

  Future<void> _checkForUpdates() async {
    final settings = context.read<ChatController>().settingsStore.settings;
    final info = await _updateService.check(settings);
    if (!mounted || info == null) return;

    final accepted = await showUpdateDialog(
      context,
      info: info,
      service: _updateService,
    );
    if (!accepted || !mounted) return;

    final opened = await _updateService.openDownload(info);
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Не удалось открыть браузер. Ссылка: ${info.url}')),
    );
  }

  void _onTextChanged() {
    final hasText = _inputController.text.trim().isNotEmpty;
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (animate) {
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _send() async {
    final text = _inputController.text;
    if (text.trim().isEmpty) return;
    _inputController.clear();
    await context.read<ChatController>().send(text);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ChatController>();
    final conversation = context.watch<ConversationStore>();
    final messages = conversation.messages;

    if (messages.length != _lastMessageCount) {
      _lastMessageCount = messages.length;
      _lastTextLength = messages.isEmpty ? 0 : messages.last.text.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    } else if (messages.isNotEmpty && messages.last.text.length != _lastTextLength) {
      _lastTextLength = messages.last.text.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        final position = _scrollController.position;
        if (position.maxScrollExtent - position.pixels < 180) {
          _scrollToBottom(animate: false);
        }
      });
    }

    return Scaffold(
      appBar: _buildAppBar(controller),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: messages.isEmpty
                    ? _EmptyState(onSuggestion: (text) {
                        context.read<ChatController>().send(text);
                      })
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.only(top: 10, bottom: 18),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[index];
                          final isLast = index == messages.length - 1;
                          return MessageBubble(
                            message: message,
                            isSpeaking: controller.isSpeaking && isLast,
                            onReplay: () => controller.replay(message),
                            onStopSpeaking: controller.stopSpeaking,
                          );
                        },
                      ),
              ),
              if (controller.isSpeaking) _speakingBar(controller),
              if (controller.voiceError != null) _voiceErrorBar(controller),
              _composer(controller),
            ],
          ),
          _ListeningOverlay(controller: controller),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ChatController controller) {
    final online = controller.serverOnline;
    final model = controller.health?.model;
    final modelLabel = model == null
        ? ''
        : ' · ${model.split('/').last.split(':').first}';

    final (String status, Color color) = switch (online) {
      true => ('В сети$modelLabel', JarvisColors.success),
      false => ('Нет связи с ядром', JarvisColors.danger),
      null => ('Проверка связи…', JarvisColors.muted),
    };

    return AppBar(
      toolbarHeight: 72,
      titleSpacing: 16,
      title: Row(
        children: [
          JarvisOrb(
            size: 40,
            state: controller.isListening
                ? OrbState.listening
                : controller.isSending
                    ? OrbState.thinking
                    : controller.isSpeaking
                        ? OrbState.speaking
                        : online == false
                            ? OrbState.offline
                            : OrbState.idle,
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('J.A.R.V.I.S.', style: orbitron(size: 17)),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    status,
                    style: const TextStyle(
                      fontSize: 11,
                      color: JarvisColors.muted,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Очистить диалог',
          onPressed: () => _confirmClear(context),
          icon: const Icon(Icons.auto_delete_outlined,
              color: JarvisColors.muted),
        ),
        IconButton(
          tooltip: 'Настройки',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
          icon: const Icon(Icons.tune_rounded, color: JarvisColors.muted),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: JarvisColors.surfaceAlt,
        title: const Text('Очистить диалог?'),
        content: const Text(
          'История переписки будет удалена без возможности восстановления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: JarvisColors.danger),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<ChatController>().clearConversation();
    }
  }

  Widget _speakingBar(ChatController controller) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: JarvisColors.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JarvisColors.gold.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq_rounded,
              size: 16, color: JarvisColors.gold),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Озвучиваю ответ…',
              style: TextStyle(fontSize: 13, color: JarvisColors.gold),
            ),
          ),
          InkWell(
            onTap: controller.stopSpeaking,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'СТОП',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: JarvisColors.gold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _voiceErrorBar(ChatController controller) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: JarvisColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JarvisColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic_off_rounded,
              size: 16, color: JarvisColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              controller.voiceError!,
              style: const TextStyle(fontSize: 12, color: JarvisColors.danger),
            ),
          ),
          IconButton(
            onPressed: controller.clearVoiceError,
            icon: const Icon(Icons.close_rounded,
                size: 16, color: JarvisColors.muted),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _composer(ChatController controller) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            JarvisColors.bg.withValues(alpha: 0.0),
            JarvisColors.bg,
          ],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              focusNode: _focusNode,
              minLines: 1,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 16),
              onSubmitted: (_) => _send(),
              decoration: const InputDecoration(
                hintText: 'Спросите Джарвиса…',
              ),
            ),
          ),
          const SizedBox(width: 10),
          _primaryButton(controller),
        ],
      ),
    );
  }

  Widget _primaryButton(ChatController controller) {
    if (controller.isSending) {
      return _roundButton(
        icon: Icons.stop_rounded,
        color: JarvisColors.danger,
        onTap: controller.stopGenerating,
        tooltip: 'Остановить ответ',
      );
    }
    if (_hasText) {
      return _roundButton(
        icon: Icons.arrow_upward_rounded,
        color: JarvisColors.cyan,
        onTap: _send,
        tooltip: 'Отправить',
      );
    }
    return _roundButton(
      icon: Icons.mic_rounded,
      color: JarvisColors.cyan,
      onTap: controller.startVoice,
      tooltip: 'Голосовой ввод',
      pulse: true,
    );
  }

  Widget _roundButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required String tooltip,
    bool pulse = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        radius: 28,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                color.withValues(alpha: 0.95),
                color.withValues(alpha: 0.55),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: pulse ? 0.35 : 0.2),
                blurRadius: pulse ? 18 : 10,
                spreadRadius: pulse ? 2 : 0,
              ),
            ],
          ),
          child: Icon(icon, color: const Color(0xFF00141A), size: 24),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  static const _suggestions = [
    'Что ты умеешь, Джарвис?',
    'Который сейчас час?',
    'Расскажи короткий анекдот',
    'Дай совет на день',
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const JarvisOrb(size: 132, animate: true),
            const SizedBox(height: 28),
            Text('ДОБРЫЙ ДЕНЬ, СЭР', style: orbitron(size: 16, letterSpacing: 4)),
            const SizedBox(height: 10),
            const Text(
              'Все системы в норме. Нажмите на микрофон, чтобы говорить, '
              'или напишите сообщение.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.45,
                color: JarvisColors.muted,
              ),
            ),
            const SizedBox(height: 26),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _suggestions
                  .map(
                    (text) => ActionChip(
                      label: Text(text),
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        color: JarvisColors.cyan,
                      ),
                      backgroundColor:
                          JarvisColors.cyan.withValues(alpha: 0.06),
                      side: BorderSide(
                        color: JarvisColors.cyan.withValues(alpha: 0.2),
                      ),
                      onPressed: () => onSuggestion(text),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListeningOverlay extends StatelessWidget {
  const _ListeningOverlay({required this.controller});

  final ChatController controller;

  @override
  Widget build(BuildContext context) {
    final visible = controller.isListening;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Container(
              color: JarvisColors.bg.withValues(alpha: 0.82),
              child: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GestureDetector(
                      onTap: controller.stopVoiceAndSend,
                      child: const JarvisOrb(
                        size: 190,
                        state: OrbState.listening,
                      ),
                    ),
                    const SizedBox(height: 34),
                    Text(
                      'СЛУШАЮ',
                      style: orbitron(
                        size: 13,
                        color: JarvisColors.gold,
                        letterSpacing: 5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        controller.partialTranscript.isEmpty
                            ? 'Говорите, сэр…'
                            : controller.partialTranscript,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: controller.partialTranscript.isEmpty ? 16 : 20,
                          height: 1.35,
                          color: controller.partialTranscript.isEmpty
                              ? JarvisColors.muted
                              : JarvisColors.text,
                        ),
                      ),
                    ),
                    if (controller.voiceError != null) ...[
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          controller.voiceError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: JarvisColors.danger,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 40),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _overlayButton(
                          icon: Icons.close_rounded,
                          label: 'Отмена',
                          color: JarvisColors.muted,
                          onTap: controller.cancelVoice,
                        ),
                        const SizedBox(width: 20),
                        _overlayButton(
                          icon: Icons.check_rounded,
                          label: 'Отправить',
                          color: JarvisColors.cyan,
                          onTap: controller.stopVoiceAndSend,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Нажмите на орб, чтобы отправить',
                      style: TextStyle(fontSize: 11, color: JarvisColors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlayButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: color.withValues(alpha: 0.45)),
          color: color.withValues(alpha: 0.06),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: color,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
