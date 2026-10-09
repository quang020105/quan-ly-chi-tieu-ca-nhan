import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_validation.dart';

CalendarDate date(int year, int month, int day) {
  return (CalendarDate.create(year, month, day) as Success<CalendarDate>).value;
}

void main() {
  final validators = <String, DomainResult<int> Function(int)>{
    'transaction': validateTransactionAmount,
    'budget': validateBudgetLimit,
    'savings': validateSavingsTarget,
  };
  for (final entry in validators.entries) {
    group(entry.key, () {
      for (final amount in [-1, 0]) {
        test('rejects $amount', () {
          final result = entry.value(amount) as Failure<int>;
          expect(result.code, DomainErrorCode.amountBelowMinimum);
        });
      }
      for (final amount in [1, 500000000, 1000000000]) {
        test('accepts $amount unchanged', () {
          expect((entry.value(amount) as Success<int>).value, amount);
        });
      }
      test('rejects upper bound + 1', () {
        final result = entry.value(1000000001) as Failure<int>;
        expect(result.code, DomainErrorCode.amountAboveMaximum);
      });
    });
  }

  test('validates dates without accepting normalized invalid input', () {
    for (final parts in [
      (2025, 2, 29),
      (2026, 13, 1),
      (2026, 0, 1),
      (2026, 4, 31),
      (2026, 1, 0),
      (2026, 1, -1),
    ]) {
      final result = validateCalendarDateParts(parts.$1, parts.$2, parts.$3);
      expect(
        (result as Failure<CalendarDate>).code,
        DomainErrorCode.invalidDate,
      );
    }
    expect(
      validateCalendarDateParts(2024, 2, 29),
      isA<Success<CalendarDate>>(),
    );
    // Generic calendar validity; the transaction feature applies its date rule.
    expect(validateCalendarDateParts(2099, 1, 1), isA<Success<CalendarDate>>());
  });

  test('date range allows equality and both endpoints', () {
    final start = date(2026, 10, 1);
    final end = date(2026, 10, 8);
    expect(validateFilterDateRange(start, end), isA<Success>());
    expect(validateFilterDateRange(start, start), isA<Success>());
    expect(
      (validateFilterDateRange(end, start) as Failure).code,
      DomainErrorCode.reversedDateRange,
    );
    for (final included in [start, date(2026, 10, 4), end]) {
      expect(isDateInInclusiveRange(included, start, end), isTrue);
    }
    expect(isDateInInclusiveRange(date(2026, 9, 30), start, end), isFalse);
    expect(isDateInInclusiveRange(date(2026, 10, 9), start, end), isFalse);
  });

  test('fixed clock crosses midnight according to Vietnam timezone', () {
    final before = FixedClock(DateTime.utc(2026, 10, 7, 16, 59, 59));
    final after = FixedClock(DateTime.utc(2026, 10, 7, 17));
    expect(before.today(), date(2026, 10, 7));
    expect(after.today(), date(2026, 10, 8));
    expect(after.now().hour, 0);
    expect(after.now().timeZoneOffset, const Duration(hours: 7));
    expect(after.now(), after.now());
  });
}
