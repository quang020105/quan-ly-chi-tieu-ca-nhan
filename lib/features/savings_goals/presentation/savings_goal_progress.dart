import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_progress.dart';
import 'savings_goal_formatting.dart';

class SavingsGoalProgress extends StatelessWidget {
  const SavingsGoalProgress({super.key, required this.goal});
  final SavingsGoal goal;

  @override
  Widget build(BuildContext context) {
    final progress = calculateSavingsProgress(
      savedAmount: goal.savedAmount,
      targetAmount: goal.targetAmount,
    );
    final label = formatGoalPercent(progress);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Đã đạt ${formatGoalVnd(goal.savedAmount)} / ${formatGoalVnd(goal.targetAmount)}',
          style: AppTextStyles.amount(
            context,
            color: AppColors.primary,
            size: 20,
          ),
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: indicatorValue(progress),
          minHeight: 10,
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          semanticsLabel: 'Tiến độ mục tiêu',
          semanticsValue: label,
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.end,
          style: Theme.of(
            context,
          ).textTheme.titleMedium!.copyWith(color: AppColors.primary),
        ),
      ],
    );
  }
}
