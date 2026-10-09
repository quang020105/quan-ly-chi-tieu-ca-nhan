import 'package:flutter/material.dart';

abstract final class AppColors {
  static const primary = Color(0xFF0F766E);
  static const primaryContainer = Color(0xFFDFF7F3);
  static const accent = Color(0xFF14B8A6);
  static const background = Color(0xFFF6FBFA);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF1F2937);
  static const textSecondary = Color(0xFF6B7280);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFDC2626);
  static const border = Color(0xFFE5E7EB);

  // Semantic tints and readable foregrounds, kept with the design tokens.
  static const successTint = Color(0xFFEDF9F0);
  static const expenseTint = Color(0xFFFFF1EF);
  static const warningTint = Color(0xFFFFF7E6);
  static const warningText = Color(0xFF92400E);
  static const successText = Color(0xFF15803D);
  static const errorTint = Color(0xFFFEF2F2);
  static const chartColors = [
    primary,
    accent,
    Color(0xFF5EEAD4),
    Color(0xFF115E59),
    Color(0xFF99DAD1),
    Color(0xFF2F9B91),
  ];
}
