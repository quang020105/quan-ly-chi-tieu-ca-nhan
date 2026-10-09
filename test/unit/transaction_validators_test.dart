import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_category_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_date_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_note_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_type_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_validation.dart';

CalendarDate date(int y, int m, int d) =>
    (CalendarDate.create(y, m, d) as Success<CalendarDate>).value;
void main() {
  test('type required and exact income/expense only', () {
    for (final value in [null, '']) {
      expect(
        (validateTransactionType(value) as Failure).code,
        DomainErrorCode.transactionTypeRequired,
      );
    }
    for (final value in ['Income', 'income ', 'saving', ' ']) {
      expect(
        (validateTransactionType(value) as Failure).code,
        DomainErrorCode.invalidTransactionType,
      );
    }
    expect(
      (validateTransactionType('income') as Success).value,
      TransactionType.income,
    );
    expect(
      (validateTransactionType('expense') as Success).value,
      TransactionType.expense,
    );
  });
  for (final entry in <int, DomainErrorCode>{
    0: DomainErrorCode.amountBelowMinimum,
    -1: DomainErrorCode.amountBelowMinimum,
    1000000001: DomainErrorCode.amountAboveMaximum,
  }.entries) {
    test('reject amount ${entry.key} for int and raw string', () {
      for (final value in [entry.key, '${entry.key}']) {
        expect((validateTransactionAmount(value) as Failure).code, entry.value);
      }
    });
  }
  for (final amount in [1, 1000000000]) {
    test('accept inclusive amount $amount unchanged', () {
      for (final value in [amount, ' $amount ']) {
        expect(
          (const TransactionAmountValidator().validate(value) as Success<int>)
              .value,
          amount,
        );
      }
    });
  }
  test('amount blank, decimal, malformed and wrong runtime type rejected', () {
    for (final value in [null, '', ' ']) {
      expect(
        (validateTransactionAmount(value) as Failure).code,
        DomainErrorCode.transactionAmountRequired,
      );
    }
    for (final value in [1.5, 1.0, '1.5', '1,5', '1e3', '0x10', true, 'abc']) {
      expect(
        (validateTransactionAmount(value) as Failure).code,
        DomainErrorCode.transactionAmountNotInteger,
      );
    }
  });
  test(
    'date required, calendar valid, today accepted and tomorrow rejected',
    () {
      final today = date(2026, 10, 8);
      expect(
        (validateTransactionDate(null, today) as Failure).code,
        DomainErrorCode.transactionDateRequired,
      );
      expect(
        validateTransactionDate(today, today),
        isA<Success<CalendarDate>>(),
      );
      expect(
        validateTransactionDate(date(2000, 1, 1), today),
        isA<Success<CalendarDate>>(),
      );
      expect(
        (validateTransactionDate(date(2026, 10, 9), today) as Failure).code,
        DomainErrorCode.transactionDateInFuture,
      );
      for (final raw in [null, '', ' ']) {
        expect(
          (const TransactionDateValidator().validate(raw, today) as Failure)
              .code,
          DomainErrorCode.transactionDateRequired,
        );
      }
      for (final raw in ['2025-02-29', '2026-04-31', '2026-13-1', 'bad']) {
        expect(
          (const TransactionDateValidator().validate(raw, today) as Failure)
              .code,
          DomainErrorCode.invalidDate,
        );
      }
      expect(
        const TransactionDateValidator().validate('2024-02-29', today),
        isA<Success<CalendarDate>>(),
      );
    },
  );
  test('Vietnam clock controls the day at UTC 17:00', () {
    final transactionDate = date(2026, 10, 8);
    final before = FixedClock(DateTime.utc(2026, 10, 7, 16, 59, 59));
    final after = FixedClock(DateTime.utc(2026, 10, 7, 17));
    expect(
      validateTransactionDate(transactionDate, before.today()),
      isA<Failure<CalendarDate>>(),
    );
    expect(
      validateTransactionDate(transactionDate, after.today()),
      isA<Success<CalendarDate>>(),
    );
  });
  test('note optional, preserved verbatim, 255 accepted / 256 rejected', () {
    expect((validateTransactionNote(null) as Success<String>).value, '');
    expect(
      (validateTransactionNote('  note \n ') as Success<String>).value,
      '  note \n ',
    );
    expect(
      validateTransactionNote(List.filled(255, 'a').join()),
      isA<Success<String>>(),
    );
    expect(
      (validateTransactionNote(List.filled(256, 'a').join()) as Failure).code,
      DomainErrorCode.transactionNoteTooLong,
    );
    expect(
      validateTransactionNote(List.filled(255, '🙂').join()),
      isA<Success<String>>(),
    );
    expect(
      validateTransactionNote(List.filled(256, '🙂').join()),
      isA<Failure<String>>(),
    );
  });
  test(
    'category selection required, exists, owned, and matches transaction type',
    () {
      const income = Category(
        id: 'i',
        ownerId: 'a',
        name: 'Salary',
        type: CategoryType.income,
      );
      const expense = Category(
        id: 'e',
        ownerId: 'a',
        name: 'Food',
        type: CategoryType.expense,
      );
      for (final id in [null, '', ' ']) {
        expect(
          (validateTransactionCategorySelection(id) as Failure).code,
          DomainErrorCode.transactionCategoryRequired,
        );
      }
      expect(
        (validateCategoryForTransaction(null, 'a', TransactionType.income)
                as Failure)
            .code,
        DomainErrorCode.transactionCategoryNotFound,
      );
      expect(
        (validateCategoryForTransaction(income, 'b', TransactionType.income)
                as Failure)
            .code,
        DomainErrorCode.permissionDenied,
      );
      expect(
        validateCategoryForTransaction(income, 'a', TransactionType.income),
        isA<Success<Category>>(),
      );
      expect(
        validateCategoryForTransaction(expense, 'a', TransactionType.expense),
        isA<Success<Category>>(),
      );
      expect(
        (validateCategoryForTransaction(income, 'a', TransactionType.expense)
                as Failure)
            .code,
        DomainErrorCode.transactionCategoryTypeMismatch,
      );
      expect(
        (validateCategoryForTransaction(expense, 'a', TransactionType.income)
                as Failure)
            .code,
        DomainErrorCode.transactionCategoryTypeMismatch,
      );
    },
  );
}
