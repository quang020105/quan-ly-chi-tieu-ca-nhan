import 'package:flutter/material.dart';
import 'app_colors.dart';

abstract final class AppTextStyles {
  static TextTheme get light =>
      const TextTheme(
            headlineMedium: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              height: 1.25,
              letterSpacing: -.5,
            ),
            headlineSmall: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              height: 1.3,
              letterSpacing: -.3,
            ),
            titleLarge: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
            titleMedium: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
            titleSmall: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
            bodyLarge: TextStyle(fontSize: 16, height: 1.5),
            bodyMedium: TextStyle(fontSize: 14, height: 1.5),
            bodySmall: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
            labelLarge: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
            labelMedium: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
            labelSmall: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          )
          .apply(
            fontFamily: 'NotoSans',
            bodyColor: AppColors.textPrimary,
            displayColor: AppColors.textPrimary,
          )
          .copyWith(
            bodySmall: const TextStyle(
              fontFamily: 'NotoSans',
              fontSize: 12,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          );

  static TextStyle amount(
    BuildContext context, {
    Color? color,
    double size = 26,
  }) => Theme.of(context).textTheme.headlineSmall!.copyWith(
    fontSize: size,
    color: color ?? AppColors.textPrimary,
    fontFeatures: const [FontFeature.tabularFigures()],
    letterSpacing: -.5,
  );
  static TextStyle secondary(BuildContext context) => Theme.of(
    context,
  ).textTheme.bodyMedium!.copyWith(color: AppColors.textSecondary);
}
