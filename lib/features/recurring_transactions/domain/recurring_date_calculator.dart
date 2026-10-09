import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import 'recurring_schedule.dart';

abstract interface class DateRecurrencePolicy {
  DomainResult<CalendarDate> nextMonth(CalendarDate current);
}

/// Implementation choice for unspecified MONTH edge dates: clamp to the last
/// valid day in the next month. Subsequent MONTH steps use that resulting day.
final class ClampToMonthEndPolicy implements DateRecurrencePolicy {
  const ClampToMonthEndPolicy();
  @override
  DomainResult<CalendarDate> nextMonth(CalendarDate current) {
    var year = current.year;
    var month = current.month + 1;
    if (month > 12) {
      month = 1;
      year++;
    }
    try {
      final lastDay = DateTime.utc(year, month + 1, 0).day;
      var day = current.day;
      if (day > lastDay) {
        day = lastDay;
      }
      return CalendarDate.create(year, month, day);
    } on ArgumentError {
      return const Failure(DomainErrorCode.invalidDate);
    }
  }
}

DomainResult<CalendarDate> calculateNextDueDate(
  CalendarDate currentDueDate,
  RecurringFrequency frequency, {
  DateRecurrencePolicy policy = const ClampToMonthEndPolicy(),
}) {
  switch (frequency) {
    case RecurringFrequency.day:
      return addRecurringDays(currentDueDate, 1);
    case RecurringFrequency.week:
      return addRecurringDays(currentDueDate, 7);
    case RecurringFrequency.month:
      return policy.nextMonth(currentDueDate);
  }
}

/// Calendar arithmetic for DAY/WEEK; public to test representability directly.
DomainResult<CalendarDate> addRecurringDays(CalendarDate current, int days) {
  try {
    final next = DateTime.utc(current.year, current.month, current.day + days);
    return CalendarDate.create(next.year, next.month, next.day);
  } on ArgumentError {
    return const Failure(DomainErrorCode.invalidDate);
  }
}

final class RecurringDateCalculator {
  const RecurringDateCalculator({this.policy = const ClampToMonthEndPolicy()});
  final DateRecurrencePolicy policy;
  DomainResult<CalendarDate> next(
    CalendarDate current,
    RecurringFrequency frequency,
  ) => calculateNextDueDate(current, frequency, policy: policy);
}
