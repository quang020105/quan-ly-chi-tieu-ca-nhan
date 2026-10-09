enum BudgetScope { allExpenses, category }

enum BudgetStatus { normal, nearLimit, exhausted, exceeded }

final class BudgetPeriod {
  const BudgetPeriod({required this.month, required this.year});
  final int month;
  final int year;
}

final class BudgetScopeSelection {
  const BudgetScopeSelection({required this.scope, this.categoryId});
  final BudgetScope scope;
  final String? categoryId;
}

final class BudgetInput {
  const BudgetInput({
    required this.month,
    required this.year,
    required this.scope,
    required this.limitAmount,
    this.categoryId,
  });
  final Object? month;
  final Object? year;
  final String? scope;
  final String? categoryId;
  final Object? limitAmount;
}

final class BudgetDraft {
  const BudgetDraft({
    required this.period,
    required this.selection,
    required this.limitAmount,
    this.categoryName = '',
  });
  final BudgetPeriod period;
  final BudgetScopeSelection selection;
  final int limitAmount;
  final String categoryName;
}

final class Budget {
  const Budget({required this.id, required this.ownerId, required this.draft});
  final String id;
  final String ownerId;
  final BudgetDraft draft;
}

final class BudgetProgress {
  const BudgetProgress({
    required this.budget,
    required this.spent,
    required this.remaining,
    required this.usagePercentage,
    required this.status,
  });
  final Budget budget;
  final int spent;
  final int remaining;
  final double usagePercentage;
  final BudgetStatus status;
}
