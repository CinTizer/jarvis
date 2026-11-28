import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

enum OrbState { idle, listening, thinking, speaking, offline }

class JarvisOrb extends StatefulWidget {
  const JarvisOrb({
    super.key,
    this.size = 44,
    this.state = OrbState.idle,
    this.animate = true,
  });

  final double size;
  final OrbState state;
  final bool animate;

  @override
  State<JarvisOrb> createState() => _JarvisOrbState();
}

class _JarvisOrbState extends State<JarvisOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant JarvisOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _color {
    switch (widget.state) {
      case OrbState.listening:
        return JarvisColors.gold;
      case OrbState.offline:
        return JarvisColors.danger;
      case OrbState.thinking:
      case OrbState.speaking:
      case OrbState.idle:
        return JarvisColors.cyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _OrbPainter(
              progress: _controller.value,
              color: _color,
              state: widget.state,
            ),
          );
        },
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.progress,
    required this.color,
    required this.state,
  });

  final double progress;
  final Color color;
  final OrbState state;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final pulse = state == OrbState.listening
        ? 0.5 + 0.5 * math.sin(progress * math.pi * 6)
        : 0.5 + 0.5 * math.sin(progress * math.pi * 2);

    // Внешнее свечение
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.35 + 0.25 * pulse),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, glow);

    // Ядро
    final coreRadius = radius * (state == OrbState.listening ? 0.42 + 0.06 * pulse : 0.38);
    final core = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.95),
          color,
          color.withValues(alpha: 0.35),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: coreRadius));
    canvas.drawCircle(center, coreRadius, core);

    // Кольца
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, radius * 0.06)
      ..color = color.withValues(alpha: 0.75);

    final ringRadius = radius * 0.8;
    final sweep = state == OrbState.thinking ? 2.2 : 1.5;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: ringRadius),
      progress * math.pi * 2 * (state == OrbState.thinking ? 3 : 1),
      sweep,
      false,
      ringPaint,
    );

    final secondRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, radius * 0.035)
      ..color = color.withValues(alpha: 0.4);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: ringRadius * 0.72),
      -progress * math.pi * 2 * 1.7,
      1.1,
      false,
      secondRing,
    );

    // Тики по окружности
    if (size.shortestSide > 60) {
      final tick = Paint()
        ..strokeWidth = 1
        ..color = color.withValues(alpha: 0.35);
      for (var i = 0; i < 24; i++) {
        final angle = (i / 24) * math.pi * 2 + progress * math.pi * 0.4;
        final outer = center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.95);
        final inner = center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.86);
        canvas.drawLine(inner, outer, tick);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _OrbPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.state != state;
  }
}
