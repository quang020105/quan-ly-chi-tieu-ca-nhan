import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../budgets/domain/budget.dart';
import '../../budgets/domain/budget_period_validator.dart';
import '../../transactions/domain/transaction_date_validator.dart';
import '../../transactions/domain/transaction_filter_predicates.dart';
import 'dashboard_models.dart';

DomainResult<DashboardPeriod> dashboardMonthPeriod(
  Object? month,
  Object? year,
) {
  final result = validateBudgetPeriod(month, year);
  if (result is Failure<BudgetPeriod>) {
    return const Failure(DomainErrorCode.invalidDashboardPeriod);
  }
  final value = (result as Success<BudgetPeriod>).value;
  final start = CalendarDate.create(value.year, value.month, 1);
  try {
    final last = DateTime.utc(value.year, value.month + 1, 0);
    final end = CalendarDate.create(last.year, last.month, last.day);
    if (start is Failure<CalendarDate>) {
      return const Failure(DomainErrorCode.invalidDashboardPeriod);
    }
    if (end is Failure<CalendarDate>) {
      return const Failure(DomainErrorCode.invalidDashboardPeriod);
    }
    return Success(
      DashboardPeriod(
        from: (start as Success<CalendarDate>).value,
        to: (end as Success<CalendarDate>).value,
      ),
    );
  } on ArgumentError {
    return const Failure(DomainErrorCode.invalidDashboardPeriod);
  }
}

DomainResult<DashboardPeriod> validateDashboardFilter(
  DashboardFilterInput input,
  CalendarDate today,
) {
  if (input.mode == DashboardFilterMode.month) {
    return dashboardMonthPeriod(
      input.month ?? today.month,
      input.year ?? today.year,
    );
  }
  final from = parseTransactionDate(input.fromDate);
  if (from is Failure<CalendarDate>) return Failure(from.code);
  final to = parseTransactionDate(input.toDate);
  if (to is Failure<CalendarDate>) return Failure(to.code);
  final first = (from as Success<CalendarDate>).value;
  final last = (to as Success<CalendarDate>).value;
  final range = validateDateRange(first, last);
  if (range is Failure<void>) return Failure(range.code);
  return Success(DashboardPeriod(from: first, to: last));
}
