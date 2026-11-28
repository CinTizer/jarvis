import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_message.dart';
import '../theme.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.onReplay,
    this.onStopSpeaking,
    this.isSpeaking = false,
  });

  final ChatMessage message;
  final VoidCallback? onReplay;
  final VoidCallback? onStopSpeaking;
  final bool isSpeaking;

  @override
  Widget build(BuildContext context) {
    if (message.isError) {
      return _errorBubble(context);
    }
    return message.isUser ? _userBubble(context) : _assistantBubble(context);
  }

  Widget _userBubble(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        margin: const EdgeInsets.only(left: 48, right: 16, top: 6, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF123A4A), Color(0xFF0C2534)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(6),
          ),
          border: Border.all(color: JarvisColors.cyan.withValues(alpha: 0.28)),
        ),
        child: Text(
          message.text,
          style: const TextStyle(
            fontSize: 16,
            height: 1.35,
            color: JarvisColors.text,
          ),
        ),
      ),
    );
  }

  Widget _assistantBubble(BuildContext context) {
    final showCursor = message.isStreaming && message.text.isEmpty;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        margin: const EdgeInsets.only(left: 16, right: 44, top: 6, bottom: 6),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        decoration: BoxDecoration(
          color: JarvisColors.surface.withValues(alpha: 0.92),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(6),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(
            color: JarvisColors.cyan.withValues(alpha: 0.16),
          ),
          boxShadow: [
            BoxShadow(
              color: JarvisColors.cyan.withValues(alpha: 0.04),
              blurRadius: 18,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'J.A.R.V.I.S.',
              style: TextStyle(
                fontFamily: 'Orbitron',
                fontSize: 9,
                letterSpacing: 2.4,
                color: JarvisColors.cyan,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            if (showCursor)
              const _ThinkingDots()
            else
              SelectableText(
                message.text,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: JarvisColors.text,
                ),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  _time(message.createdAt),
                  style: const TextStyle(
                    fontSize: 10,
                    color: JarvisColors.muted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(width: 6),
                _iconButton(
                  icon: isSpeaking ? Icons.stop_rounded : Icons.volume_up_rounded,
                  tooltip: isSpeaking ? 'Остановить озвучку' : 'Озвучить',
                  onTap: isSpeaking ? onStopSpeaking : onReplay,
                ),
                _iconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Копировать',
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: message.text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Скопировано, сэр.')),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorBubble(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: JarvisColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JarvisColors.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: JarvisColors.danger, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              message.text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: JarvisColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconButton({
    required IconData icon,
    required String tooltip,
    VoidCallback? onTap,
  }) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(icon, size: 16, color: JarvisColors.muted),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
      splashRadius: 18,
    );
  }

  String _time(DateTime time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _ThinkingDots extends StatefulWidget {
  const _ThinkingDots();

  @override
  State<_ThinkingDots> createState() => _ThinkingDotsState();
}

class _ThinkingDotsState extends State<_ThinkingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          children: List.generate(3, (index) {
            final phase = (_controller.value * 3 - index).clamp(0.0, 1.0);
            final opacity = 0.3 + 0.7 * (1 - (phase - 0.5).abs() * 2).clamp(0.0, 1.0);
            return Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: JarvisColors.cyan.withValues(alpha: opacity),
              ),
            );
          }),
        );
      },
    );
  }
}
