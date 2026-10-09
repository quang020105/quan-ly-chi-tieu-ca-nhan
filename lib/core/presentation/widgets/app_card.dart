import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
    this.color = AppColors.surface,
    this.borderColor = AppColors.border,
    this.emphasized = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color, borderColor;
  final bool emphasized;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: borderColor),
      boxShadow: [
        BoxShadow(
          color: AppColors.primary.withValues(alpha: emphasized ? .07 : .025),
          blurRadius: emphasized ? 24 : 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}

class AppIconTile extends StatelessWidget {
  const AppIconTile(
    this.icon, {
    super.key,
    this.color = AppColors.primary,
    this.background = AppColors.primaryContainer,
    this.size = 44,
  });
  final IconData icon;
  final Color color, background;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.input),
      ),
      child: Icon(icon, size: size * .5, color: color),
    ),
  );
}
