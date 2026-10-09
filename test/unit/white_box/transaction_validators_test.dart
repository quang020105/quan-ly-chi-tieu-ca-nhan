import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_category_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_date_validator.dart';
import '../../support/white_box_cases.dart';

CalendarDate calendar(int day) =>
    (CalendarDate.create(2026, 10, day) as Success<CalendarDate>).value;
void main() {
  for (final data in transactionDateCases) {
    test('validateTransactionDate_${data.name}', () {
      final today = calendar(8);
      final date = data.day == null ? null : calendar(data.day!);
      final result = validateTransactionDate(date, today);
      if (data.error != null) {
        expect(result, isA<Failure<CalendarDate>>());
        expect((result as Failure<CalendarDate>).code, data.error);
      } else {
        expect(result, isA<Success<CalendarDate>>());
        expect((result as Success<CalendarDate>).value, same(date));
      }
    });
  }
  for (final data in transactionCategoryCases) {
    test('validateCategoryForTransaction_${data.name}', () {
      final category = data.kind == null
          ? null
          : Category(
              id: 'c',
              ownerId: data.owner,
              name: 'Danh mục',
              type: CategoryType.values.byName(data.kind!),
            );
      final type = TransactionType.values.byName(data.transactionType);
      final result = validateCategoryForTransaction(category, 'a', type);
      if (data.error != null) {
        expect(result, isA<Failure<Category>>());
        expect((result as Failure<Category>).code, data.error);
      } else {
        expect(result, isA<Success<Category>>());
        expect((result as Success<Category>).value, same(category));
      }
    });
  }
}
