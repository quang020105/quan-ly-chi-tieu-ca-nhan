import '../../../core/errors/domain_result.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_validation.dart';
import '../../transactions/domain/transaction_filter_predicates.dart';
import 'dashboard_models.dart';

/// Shared eligibility/deduplication step, exposed for direct domain tests.
Iterable<FinancialTransaction> selectDashboardTransactions({
  required Iterable<FinancialTransaction> transactions,
  required String ownerId,
  required DashboardPeriod period,
  required TransactionType type,
}) sync* {
  final seen = <String>{};
  for (final item in transactions) {
    if (item.ownerId != ownerId) {
      continue;
    }
    if (item.draft.type != type) {
      continue;
    }
    if (!matchesDate(item.draft.transactionDate, period.from, period.to)) {
      continue;
    }
    if (validateTransactionAmount(item.draft.amount) is Failure<int>) {
      continue;
    }
    if (seen.contains(item.id)) {
      continue;
    }
    seen.add(item.id);
    yield item;
  }
}

int calculateTotalIncome({
  required Iterable<FinancialTransaction> transactions,
  required String ownerId,
  required DashboardPeriod period,
}) {
  var total = 0;
  for (final item in selectDashboardTransactions(
    transactions: transactions,
    ownerId: ownerId,
    period: period,
    type: TransactionType.income,
  )) {
    total += item.draft.amount;
  }
  return total;
}

int calculateTotalExpense({
  required Iterable<FinancialTransaction> transactions,
  required String ownerId,
  required DashboardPeriod period,
}) {
  var total = 0;
  for (final item in selectDashboardTransactions(
    transactions: transactions,
    ownerId: ownerId,
    period: period,
    type: TransactionType.expense,
  )) {
    total += item.draft.amount;
  }
  return total;
}

int calculateDifference(int totalIncome, int totalExpense) =>
    totalIncome - totalExpense;
double calculateCategoryShare(int categoryExpense, int totalExpense) {
  if (totalExpense == 0) return 0;
  return categoryExpense / totalExpense * 100;
}

List<CategoryExpense> groupExpensesByCategory({
  required Iterable<FinancialTransaction> transactions,
  required String ownerId,
  required DashboardPeriod period,
}) {
  final totals = <String, int>{}, names = <String, String>{};
  var total = 0;
  for (final item in selectDashboardTransactions(
    transactions: transactions,
    ownerId: ownerId,
    period: period,
    type: TransactionType.expense,
  )) {
    final id = item.draft.categoryId;
    totals[id] = (totals[id] ?? 0) + item.draft.amount;
    names.putIfAbsent(id, () => item.draft.categoryName);
    total += item.draft.amount;
  }
  final groups = totals.entries
      .map(
        (entry) => CategoryExpense(
          categoryId: entry.key,
          categoryName: names[entry.key]!,
          amount: entry.value,
          share: calculateCategoryShare(entry.value, total),
        ),
      )
      .toList();
  groups.sort((left, right) {
    final amount = right.amount.compareTo(left.amount);
    if (amount != 0) return amount;
    return left.categoryId.compareTo(right.categoryId);
  });
  return List.unmodifiable(groups);
}

/// Implementation display policy when no denominator: expose no percentage,
/// retain absolute totals/difference. No infinity or synthetic growth rate.
MonthComparison calculateMonthComparison({
  required int currentExpense,
  required int previousExpense,
}) {
  final difference = currentExpense - previousExpense;
  double? percentage;
  MonthComparisonState state;
  if (previousExpense == 0) {
    percentage = null;
    if (currentExpense == 0) {
      state = MonthComparisonState.noExpenses;
    } else {
      state = MonthComparisonState.noBaseline;
    }
  } else {
    percentage = difference / previousExpense * 100;
    if (difference > 0) {
      state = MonthComparisonState.increased;
    } else if (difference < 0) {
      state = MonthComparisonState.decreased;
    } else {
      state = MonthComparisonState.unchanged;
    }
  }
  return MonthComparison(
    currentExpense: currentExpense,
    previousExpense: previousExpense,
    difference: difference,
    state: state,
    percentageChange: percentage,
  );
}

final class DashboardCalculator {
  const DashboardCalculator();
  DashboardSummary calculate({
    required List<FinancialTransaction> transactions,
    required String ownerId,
    required DashboardPeriod period,
    required DashboardPeriod currentMonth,
    required DashboardPeriod previousMonth,
  }) {
    final income = calculateTotalIncome(
      transactions: transactions,
      ownerId: ownerId,
      period: period,
    );
    final expense = calculateTotalExpense(
      transactions: transactions,
      ownerId: ownerId,
      period: period,
    );
    final current = calculateTotalExpense(
      transactions: transactions,
      ownerId: ownerId,
      period: currentMonth,
    );
    final previous = calculateTotalExpense(
      transactions: transactions,
      ownerId: ownerId,
      period: previousMonth,
    );
    return DashboardSummary(
      period: period,
      totalIncome: income,
      totalExpense: expense,
      balanceDifference: calculateDifference(income, expense),
      categories: groupExpensesByCategory(
        transactions: transactions,
        ownerId: ownerId,
        period: period,
      ),
      comparison: calculateMonthComparison(
        currentExpense: current,
        previousExpense: previous,
      ),
      comparisonCurrentPeriod: currentMonth,
      comparisonPreviousPeriod: previousMonth,
    );
  }
}
