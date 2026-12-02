import 'package:flutter/material.dart';

class T {
  static const bg = Color(0xFF0E1116);
  static const panel = Color(0xFF161B22);
  static const line = Color(0xFF2A313A);
  static const text = Color(0xFFE6EDF3);
  static const dim = Color(0xFF8B96A5);
  static const accent = Color(0xFF4C8DFF);
  static const good = Color(0xFF3FB950);
  static const warn = Color(0xFFD29922);
  static const bad = Color(0xFFF85149);

  static ThemeData theme() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          surface: panel,
          primary: accent,
          onSurface: text,
        ),
        fontFamily: 'system-ui',
      );
}
