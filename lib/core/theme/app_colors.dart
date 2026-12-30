import 'package:flutter/material.dart';

/// DocMind Local — Emerald + Gold theme (final, prototype v4).
class AppColors {
  AppColors._();

  static const Color emerald = Color(0xFF0B6B4F);
  static const Color deepForest = Color(0xFF08231B);
  static const Color gold = Color(0xFFC99A2C);
  static const Color goldDark = Color(0xFF8A6414);
  static const Color ivory = Color(0xFFFAF6EC);
  static const Color ink = Color(0xFF1D2419);
  static const Color muted = Color(0xFF77694F);
  static const Color border = Color(0xFFE9DFC9);
  static const Color card = Colors.white;
  static const Color emeraldTint = Color(0xFFE9F4EC);
  static const Color goldTint = Color(0xFFFDF3D7);
  static const Color error = Color(0xFFD92D20);
  static const Color success = Color(0xFF027A48);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [emerald, gold],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [deepForest, Color(0xFF0E5C3F), Color(0xFF8A6414)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
