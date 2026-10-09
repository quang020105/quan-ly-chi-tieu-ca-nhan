import '../../../core/errors/domain_result.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_validation.dart';
import 'budget.dart';

int calculateSpent({
  required Iterable<FinancialTransaction> transactions,
  required String ownerId,
  required BudgetPeriod period,
  required BudgetScopeSelection selection,
}) {
  var total = 0;
  final seen = <String>{};
  for (final transaction in transactions) {
    if (transaction.ownerId != ownerId) continue;
    if (transaction.draft.type != TransactionType.expense) continue;
    if (transaction.draft.transactionDate.year != period.year) continue;
    if (transaction.draft.transactionDate.month != period.month) continue;
    if (selection.scope == BudgetScope.category) {
      if (transaction.draft.categoryId != selection.categoryId) continue;
    }
    if (validateTransactionAmount(transaction.draft.amount) is Failure<int>) {
      continue;
    }
    if (seen.contains(transaction.id)) continue;
    seen.add(transaction.id);
    total += transaction.draft.amount;
  }
  return total;
}

int calculateRemaining(int limit, int spent) => limit - spent;

double calculateUsagePercentage(int limit, int spent) {
  assert(limit > 0, 'Use a validated budget limit.');
  final percentage = spent / limit * 100;
  return percentage;
}

BudgetStatus calculateBudgetStatus(int limit, int spent) {
  final percentage = calculateUsagePercentage(limit, spent);
  if (percentage < 80) {
    return BudgetStatus.normal;
  }
  if (percentage < 100) {
    return BudgetStatus.nearLimit;
  }
  if (percentage == 100) {
    return BudgetStatus.exhausted;
  }
  return BudgetStatus.exceeded;
}

final class BudgetCalculator {
  const BudgetCalculator();
  BudgetProgress calculate(
    Budget budget,
    Iterable<FinancialTransaction> transactions,
  ) {
    final spent = calculateSpent(
      transactions: transactions,
      ownerId: budget.ownerId,
      period: budget.draft.period,
      selection: budget.draft.selection,
    );
    return BudgetProgress(
      budget: budget,
      spent: spent,
      remaining: calculateRemaining(budget.draft.limitAmount, spent),
      usagePercentage: calculateUsagePercentage(
        budget.draft.limitAmount,
        spent,
      ),
      status: calculateBudgetStatus(budget.draft.limitAmount, spent),
    );
  }
}
