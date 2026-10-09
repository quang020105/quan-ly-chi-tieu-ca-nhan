import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import 'budget.dart';

DomainResult<int> _integer(Object? raw) {
  if (raw is int) return Success(raw);
  if (raw is! String) return const Failure(DomainErrorCode.invalidBudgetPeriod);
  final value = int.tryParse(raw.trim(), radix: 10);
  if (value == null) return const Failure(DomainErrorCode.invalidBudgetPeriod);
  return Success(value);
}

DomainResult<int> validateBudgetMonth(Object? raw) {
  final result = _integer(raw);
  if (result is Failure<int>) return result;
  final month = (result as Success<int>).value;
  if (month < 1) return const Failure(DomainErrorCode.invalidBudgetPeriod);
  if (month > 12) return const Failure(DomainErrorCode.invalidBudgetPeriod);
  return Success(month);
}

DomainResult<BudgetPeriod> validateBudgetPeriod(Object? month, Object? year) {
  final checkedMonth = validateBudgetMonth(month);
  if (checkedMonth is Failure<int>) return Failure(checkedMonth.code);
  final checkedYear = _integer(year);
  if (checkedYear is Failure<int>) return Failure(checkedYear.code);
  final m = (checkedMonth as Success<int>).value;
  final y = (checkedYear as Success<int>).value;
  // Calendar representability only; no comparison with today or business year range.
  if (CalendarDate.create(y, m, 1) is Failure<CalendarDate>) {
    return const Failure(DomainErrorCode.invalidBudgetPeriod);
  }
  return Success(BudgetPeriod(month: m, year: y));
}
