import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_text_styles.dart';
import 'app_card.dart';

class AppSummaryCard extends StatelessWidget {
  const AppSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.tint,
    required this.valueKey,
  });
  final String label, value, valueKey;
  final IconData icon;
  final Color color, tint;
  @override
  Widget build(BuildContext context) => AppCard(
    emphasized: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppIconTile(icon, color: color, background: tint, size: 40),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleSmall!.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          value,
          key: Key(valueKey),
          style: AppTextStyles.amount(context, color: color),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: 32,
          height: 3,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .35),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ],
    ),
  );
}
