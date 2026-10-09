import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_progress.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_validation.dart';

void main() {
  for (final entry in <int, DomainErrorCode>{
    0: DomainErrorCode.amountBelowMinimum,
    -1: DomainErrorCode.amountBelowMinimum,
    1000000001: DomainErrorCode.amountAboveMaximum,
  }.entries) {
    test('target ${entry.key} rejected for int and raw input', () {
      for (final input in [entry.key, entry.key.toString()]) {
        final result = validateSavingsTarget(input) as Failure<int>;
        expect(result.code, entry.value);
      }
    });
  }
  for (final target in [1, 1000000000]) {
    test('target $target accepted unchanged for int and raw input', () {
      for (final input in [target, ' $target ']) {
        expect((validateSavingsTarget(input) as Success<int>).value, target);
      }
    });
  }
  test('missing and non-integer values rejected without rounding', () {
    for (final input in [null, '', ' \t ']) {
      expect(
        (validateSavingsTarget(input) as Failure).code,
        DomainErrorCode.amountRequired,
      );
    }
    for (final input in [1.5, 1.0, '1.5', '1,5', '1e3', '0x10', 'abc', true]) {
      expect(
        (validateSavingsTarget(input) as Failure).code,
        DomainErrorCode.amountNotInteger,
      );
    }
  });
  test('goal name required, trimmed and no length/uniqueness policy', () {
    expect(
      (validateGoalName(' \n ') as Failure).code,
      DomainErrorCode.goalNameRequired,
    );
    expect((validateGoalName('  Mua xe  ') as Success<String>).value, 'Mua xe');
    final longName = List.filled(5000, 'x').join();
    expect((validateGoalName(longName) as Success<String>).value, longName);
  });
  test('optional deadline checks calendar only, allows past or far future', () {
    for (final value in [null, '', '  ']) {
      expect(
        (validateGoalDeadline(value) as Success<CalendarDate?>).value,
        isNull,
      );
    }
    for (final value in [
      '2000-01-01',
      '2099-12-31',
      '2024-02-29',
      '-1-01-01',
    ]) {
      expect(validateGoalDeadline(value), isA<Success<CalendarDate?>>());
    }
    for (final value in [
      '2025-02-29',
      '2026-04-31',
      '2026-13-01',
      '2026-01-00',
      '31/12/2026',
      'abc',
      '${List.filled(80, '9').join()}-01-01',
    ]) {
      expect(
        (validateGoalDeadline(value) as Failure).code,
        DomainErrorCode.invalidDate,
      );
    }
  });
  test('ownership checks both branches', () {
    expect(
      validateGoalOwnership(currentUserId: 'a', ownerId: 'a'),
      isA<Success<void>>(),
    );
    expect(
      (validateGoalOwnership(currentUserId: 'a', ownerId: 'b') as Failure).code,
      DomainErrorCode.permissionDenied,
    );
  });
  test('progress is percentage; zero, partial, met and above target', () {
    expect(calculateSavingsProgress(savedAmount: 0, targetAmount: 100), 0);
    expect(calculateSavingsProgress(savedAmount: 25, targetAmount: 100), 25);
    expect(calculateSavingsProgress(savedAmount: 100, targetAmount: 100), 100);
    expect(calculateSavingsProgress(savedAmount: 150, targetAmount: 100), 150);
    expect(calculateSavingsProgress(savedAmount: 100, targetAmount: 0), 0);
    expect(calculateSavingsProgress(savedAmount: 100, targetAmount: -1), 0);
  });
}
