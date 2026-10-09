import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

enum AppNoticeTone { success, error, info }

SnackBar appSnackBar(
  String message, {
  AppNoticeTone tone = AppNoticeTone.success,
}) {
  final (color, icon) = switch (tone) {
    AppNoticeTone.success => (AppColors.primary, Icons.check_circle_outline),
    AppNoticeTone.error => (AppColors.error, Icons.error_outline),
    AppNoticeTone.info => (AppColors.textPrimary, Icons.info_outline),
  };
  return SnackBar(
    backgroundColor: color,
    content: Row(
      children: [
        Icon(icon, color: AppColors.surface, size: 20),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(message)),
      ],
    ),
  );
}
