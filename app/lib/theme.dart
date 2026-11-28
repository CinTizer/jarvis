import 'package:flutter/material.dart';

class JarvisColors {
  static const bg = Color(0xFF05070C);
  static const surface = Color(0xFF0A1220);
  static const surfaceAlt = Color(0xFF101C30);
  static const cyan = Color(0xFF35E0FF);
  static const cyanDark = Color(0xFF0E6B80);
  static const gold = Color(0xFFFFC857);
  static const text = Color(0xFFE8F4FF);
  static const muted = Color(0xFF8296B0);
  static const danger = Color(0xFFFF6B7A);
  static const success = Color(0xFF4BE3A3);
}

class JarvisTheme {
  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: JarvisColors.bg,
      colorScheme: const ColorScheme.dark(
        primary: JarvisColors.cyan,
        secondary: JarvisColors.gold,
        surface: JarvisColors.surface,
        error: JarvisColors.danger,
        onPrimary: Color(0xFF00161C),
        onSurface: JarvisColors.text,
      ),
      fontFamily: 'Rajdhani',
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: JarvisColors.text,
        displayColor: JarvisColors.text,
        fontFamily: 'Rajdhani',
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: JarvisColors.surfaceAlt.withValues(alpha: 0.7),
        hintStyle: const TextStyle(color: JarvisColors.muted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide(
            color: JarvisColors.cyan.withValues(alpha: 0.18),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide(
            color: JarvisColors.cyan.withValues(alpha: 0.6),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: JarvisColors.surfaceAlt,
        contentTextStyle: TextStyle(color: JarvisColors.text),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: JarvisColors.cyan.withValues(alpha: 0.12),
        thickness: 1,
      ),
    );
  }
}

TextStyle orbitron({
  double size = 18,
  Color color = JarvisColors.text,
  FontWeight weight = FontWeight.w600,
  double letterSpacing = 2,
}) {
  return TextStyle(
    fontFamily: 'Orbitron',
    fontSize: size,
    color: color,
    fontWeight: weight,
    letterSpacing: letterSpacing,
  );
}
