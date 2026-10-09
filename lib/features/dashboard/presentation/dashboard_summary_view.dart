import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/presentation/app_ui.dart';
import '../../transactions/presentation/transaction_formatting.dart';
import '../domain/dashboard_models.dart';

String dashboardPercentage(double value) =>
    '${NumberFormat('0.####', 'vi_VN').format(value)}%';

class DashboardSummaryView extends StatelessWidget {
  const DashboardSummaryView({super.key, required this.summary});
  final DashboardSummary summary;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Text(
          'Kỳ ${formatTransactionDate(summary.period.from)} – ${formatTransactionDate(summary.period.to)}',
          style: AppTextStyles.secondary(context),
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 780
              ? 3
              : constraints.maxWidth >= 560
              ? 2
              : 1;
          final width =
              (constraints.maxWidth - AppSpacing.lg * (columns - 1)) / columns;
          final differenceColor = summary.balanceDifference < 0
              ? AppColors.error
              : AppColors.successText;
          return Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.lg,
            children: [
              SizedBox(
                width: width,
                child: AppSummaryCard(
                  label: 'Tổng Thu',
                  value: formatTransactionVnd(summary.totalIncome),
                  valueKey: 'dashboard-income',
                  icon: Icons.south_west_rounded,
                  color: AppColors.successText,
                  tint: AppColors.successTint,
                ),
              ),
              SizedBox(
                width: width,
                child: AppSummaryCard(
                  label: 'Tổng Chi',
                  value: formatTransactionVnd(summary.totalExpense),
                  valueKey: 'dashboard-expense',
                  icon: Icons.north_east_rounded,
                  color: AppColors.error,
                  tint: AppColors.expenseTint,
                ),
              ),
              SizedBox(
                width: width,
                child: AppSummaryCard(
                  label: 'Chênh lệch Thu – Chi',
                  value: formatTransactionVnd(summary.balanceDifference),
                  valueKey: 'dashboard-difference',
                  icon: Icons.account_balance_wallet_outlined,
                  color: differenceColor,
                  tint: summary.balanceDifference < 0
                      ? AppColors.errorTint
                      : AppColors.successTint,
                ),
              ),
            ],
          );
        },
      ),
      if (summary.totalIncome == 0 && summary.totalExpense == 0)
        const AppEmptyState(
          message: 'Chưa có giao dịch trong kỳ này.',
          icon: Icons.receipt_long_outlined,
        ),
      const SizedBox(height: AppSpacing.xxl),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSectionHeader(
              title: 'Chi theo danh mục',
              subtitle: 'Phân bổ các khoản chi trong kỳ đã chọn.',
            ),
            const SizedBox(height: AppSpacing.xl),
            if (summary.totalExpense == 0)
              const AppEmptyState(
                message: 'Chưa có dữ liệu chi tiêu.',
                icon: Icons.donut_large_rounded,
              )
            else
              _ExpenseChart(categories: summary.categories),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xxl),
      _ComparisonCard(summary: summary),
      const SizedBox(height: AppSpacing.md),
    ],
  );
}

class _ExpenseChart extends StatelessWidget {
  const _ExpenseChart({required this.categories});
  final List<CategoryExpense> categories;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 220,
        child: ExcludeSemantics(
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 48,
              sectionsSpace: 3,
              sections: [
                for (var index = 0; index < categories.length; index++)
                  PieChartSectionData(
                    value: categories[index].amount.toDouble(),
                    color: AppColors
                        .chartColors[index % AppColors.chartColors.length],
                    radius: 55,
                    showTitle: false,
                  ),
              ],
            ),
            duration: Duration.zero,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      for (var index = 0; index < categories.length; index++)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: AppSpacing.sm),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.input),
          ),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.circle,
                  size: 10,
                  color: AppColors
                      .chartColors[index % AppColors.chartColors.length],
                ),
              ),
              Text(
                categories[index].categoryName.isEmpty
                    ? 'Danh mục'
                    : categories[index].categoryName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                '${formatTransactionVnd(categories[index].amount)} · ${dashboardPercentage(categories[index].share)}',
                style: AppTextStyles.secondary(context),
              ),
            ],
          ),
        ),
    ],
  );
}

class _ComparisonCard extends StatelessWidget {
  const _ComparisonCard({required this.summary});
  final DashboardSummary summary;
  String _message(MonthComparison value) {
    switch (value.state) {
      case MonthComparisonState.noExpenses:
        return 'Hai tháng chưa có dữ liệu chi tiêu.';
      case MonthComparisonState.noBaseline:
        return 'Tháng trước chưa có chi tiêu; không tính tỷ lệ thay đổi.';
      case MonthComparisonState.increased:
        return 'Chi tăng ${dashboardPercentage(value.percentageChange!)} so với tháng trước.';
      case MonthComparisonState.decreased:
        return 'Chi giảm ${dashboardPercentage(value.percentageChange!.abs())} so với tháng trước.';
      case MonthComparisonState.unchanged:
        return 'Chi không thay đổi so với tháng trước.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = summary.comparisonCurrentPeriod.from,
        previous = summary.comparisonPreviousPeriod.from;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title:
                'So sánh Chi ${current.month}/${current.year} với ${previous.month}/${previous.year}',
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Tháng hiện tại: ${formatTransactionVnd(summary.comparison.currentExpense)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Tháng trước: ${formatTransactionVnd(summary.comparison.previousExpense)}',
            style: AppTextStyles.secondary(context),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Chênh lệch Chi: ${formatTransactionVnd(summary.comparison.difference)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.input),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.insights_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    _message(summary.comparison),
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium!.copyWith(color: AppColors.primary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
