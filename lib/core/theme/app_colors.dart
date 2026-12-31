import 'package:flutter/material.dart';

/// DocMind Local dark theme tokens (prototype v5).
/// Every button in the app uses [buttonGradient] - no exceptions.
class AppColors {
  AppColors._();

  static const bg = Color(0xFF0C1411);
  static const sidebar = Color(0xFF070D0A);
  static const border = Color(0xFF1E2B25);
  static const cardBorder = Color(0xFF24352D);
  static const aiBubble = Color(0xFF16211C);
  static const myBubble = Color(0xFF14532D);
  static const text = Color(0xFFE8F0EA);
  static const heading = Color(0xFFF2F5F3);
  static const muted = Color(0xFF93A89C);
  static const accentGreen = Color(0xFF3ECF9A);
  static const emerald = Color(0xFF0B6B4F);
  static const gold = Color(0xFFC99A2C);
  static const goldLight = Color(0xFFF0D488);
  static const chipBg = Color(0xFF2A2110);
  static const chipBorder = Color(0xFF6B5518);
  static const docChipBg = Color(0xFF12291F);
  static const docChipBorder = Color(0xFF1F4A38);
  static const deepForest = Color(0xFF08231B);
  static const gradientMid = Color(0xFF0E5C3F);
  static const gradientEnd = Color(0xFF8A6414);
  static const cream = Color(0xFFE8D9AE);
  static const sand = Color(0xFFCBBD8F);
  static const inputBg = Color(0xFF1A2620);
  static const inputBorder = Color(0xFF2A3A32);
  static const sheetBg = Color(0xFF131E19);
  static const error = Color(0xFFD92D20);

  /// The one button gradient for the whole app: green-gold mix.
  static const buttonGradient = LinearGradient(
    colors: [emerald, gold],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Starting / welcome screen gradient.
  static const startGradient = LinearGradient(
    colors: [deepForest, gradientMid, gradientEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
