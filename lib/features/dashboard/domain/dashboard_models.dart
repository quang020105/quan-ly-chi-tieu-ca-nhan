import '../../../core/time/calendar_date.dart';

enum DashboardFilterMode { month, range }

final class DashboardFilterInput {
  const DashboardFilterInput({
    this.mode = DashboardFilterMode.month,
    this.month,
    this.year,
    this.fromDate,
    this.toDate,
  });
  final DashboardFilterMode mode;
  final Object? month;
  final Object? year;
  final String? fromDate;
  final String? toDate;
  @override
  bool operator ==(Object other) {
    if (other is! DashboardFilterInput) return false;
    return mode == other.mode &&
        month == other.month &&
        year == other.year &&
        fromDate == other.fromDate &&
        toDate == other.toDate;
  }

  @override
  int get hashCode => Object.hash(mode, month, year, fromDate, toDate);
}

final class DashboardPeriod {
  const DashboardPeriod({required this.from, required this.to});
  final CalendarDate from;
  final CalendarDate to;
}

final class CategoryExpense {
  const CategoryExpense({
    required this.categoryId,
    required this.categoryName,
    required this.amount,
    required this.share,
  });
  final String categoryId;
  final String categoryName;
  final int amount;
  final double share;
}

enum MonthComparisonState {
  noExpenses,
  noBaseline,
  increased,
  decreased,
  unchanged,
}

final class MonthComparison {
  const MonthComparison({
    required this.currentExpense,
    required this.previousExpense,
    required this.difference,
    required this.state,
    required this.percentageChange,
  });
  final int currentExpense;
  final int previousExpense;
  final int difference;
  final MonthComparisonState state;
  final double? percentageChange;
}

final class DashboardSummary {
  const DashboardSummary({
    required this.period,
    required this.totalIncome,
    required this.totalExpense,
    required this.balanceDifference,
    required this.categories,
    required this.comparison,
    required this.comparisonCurrentPeriod,
    required this.comparisonPreviousPeriod,
  });
  final DashboardPeriod period;
  final int totalIncome;
  final int totalExpense;
  final int balanceDifference;
  final List<CategoryExpense> categories;
  final MonthComparison comparison;
  final DashboardPeriod comparisonCurrentPeriod;
  final DashboardPeriod comparisonPreviousPeriod;
}
