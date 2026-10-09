import 'package:flutter/material.dart';
import '../../../core/presentation/app_ui.dart';
import '../domain/budget.dart';
import 'budget_formatting.dart';

class BudgetCard extends StatelessWidget {
  const BudgetCard({
    super.key,
    required this.progress,
    required this.onEdit,
    required this.onDelete,
  });
  final BudgetProgress progress;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  @override
  Widget build(BuildContext context) {
    final budget = progress.budget;
    final warning = budgetWarning(progress.status);
    final (tone, tint) = switch (progress.status) {
      BudgetStatus.normal => (AppColors.primary, AppColors.primaryContainer),
      BudgetStatus.nearLimit => (AppColors.warning, AppColors.warningTint),
      BudgetStatus.exhausted => (AppColors.warningText, AppColors.warningTint),
      BudgetStatus.exceeded => (AppColors.error, AppColors.errorTint),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIconTile(
                  Icons.account_balance_wallet_outlined,
                  color: tone,
                  background: tint,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Ngân sách ${budget.draft.period.month}/${budget.draft.period.year}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              budget.draft.selection.scope == BudgetScope.allExpenses
                  ? 'Tất cả Chi'
                  : budget.draft.categoryName,
              style: AppTextStyles.secondary(context),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              'Hạn mức: ${formatBudgetVnd(budget.draft.limitAmount)}',
              style: AppTextStyles.secondary(context),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Đã chi: ${formatBudgetVnd(progress.spent)}',
              style: AppTextStyles.amount(context, color: tone, size: 22),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Còn lại: ${formatBudgetVnd(progress.remaining)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xl),
            LinearProgressIndicator(
              value: (progress.usagePercentage / 100).clamp(0.0, 1.0),
              color: tone,
              minHeight: 10,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              semanticsLabel: 'Mức sử dụng ngân sách',
              semanticsValue: formatBudgetPercentage(progress.usagePercentage),
            ),
            const SizedBox(height: 8),
            Text(
              'Sử dụng: ${formatBudgetPercentage(progress.usagePercentage)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: AppBadge(
                label: 'Trạng thái: ${budgetStatusLabel(progress.status)}',
                color: progress.status == BudgetStatus.nearLimit
                    ? AppColors.warningText
                    : tone,
                background: tint,
                icon: Icons.circle_outlined,
              ),
            ),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: tone),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$warning Cảnh báo chỉ để theo dõi; bạn vẫn có thể ghi thêm Chi.',
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Sửa ngân sách',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Xóa ngân sách',
                  color: AppColors.error,
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
