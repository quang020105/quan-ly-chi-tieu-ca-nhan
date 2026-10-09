import '../errors/domain_result.dart';

/// A calendar date without a time or device timezone.
final class CalendarDate implements Comparable<CalendarDate> {
  const CalendarDate._(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  static DomainResult<CalendarDate> create(int year, int month, int day) {
    DateTime normalized;
    try {
      normalized = DateTime.utc(year, month, day);
    } on ArgumentError {
      return const Failure(DomainErrorCode.invalidDate);
    }
    if (normalized.year != year) {
      return const Failure(DomainErrorCode.invalidDate);
    }
    if (normalized.month != month) {
      return const Failure(DomainErrorCode.invalidDate);
    }
    if (normalized.day != day) {
      return const Failure(DomainErrorCode.invalidDate);
    }
    return Success(CalendarDate._(year, month, day));
  }

  factory CalendarDate.fromDateTime(DateTime value) {
    return CalendarDate._(value.year, value.month, value.day);
  }

  @override
  int compareTo(CalendarDate other) {
    return DateTime.utc(
      year,
      month,
      day,
    ).compareTo(DateTime.utc(other.year, other.month, other.day));
  }

  @override
  bool operator ==(Object other) {
    if (other is! CalendarDate) return false;
    return compareTo(other) == 0;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}

DomainResult<CalendarDate> validateCalendarDateParts(
  int year,
  int month,
  int day,
) {
  return CalendarDate.create(year, month, day);
}

DomainResult<({CalendarDate start, CalendarDate end})> validateFilterDateRange(
  CalendarDate start,
  CalendarDate end,
) {
  if (start.compareTo(end) > 0) {
    return const Failure(DomainErrorCode.reversedDateRange);
  }
  return Success((start: start, end: end));
}

bool isDateInInclusiveRange(
  CalendarDate date,
  CalendarDate start,
  CalendarDate end,
) {
  if (date.compareTo(start) < 0) return false;
  if (date.compareTo(end) > 0) return false;
  return true;
}
