import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_occurrence_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'recurring_processor_test.dart' show date;

void main() {
  DomainResult<Category> lookup(DomainResult<Category> result) =>
      validateRecurringCategoryLookup(
        result: result,
        expectedCategoryId: 'e',
        ownerId: 'a',
        type: TransactionType.expense,
      );
  test(
    'recurring category lookup retains error mapping and id-before-owner precedence',
    () {
      expect(
        (lookup(const Failure(DomainErrorCode.notFound)) as Failure).code,
        DomainErrorCode.transactionCategoryNotFound,
      );
      expect(
        (lookup(const Failure(DomainErrorCode.networkFailure)) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      const wrong = Category(
        id: 'wrong',
        ownerId: 'b',
        name: 'Private',
        type: CategoryType.expense,
      );
      expect(
        (lookup(const Success(wrong)) as Failure).code,
        DomainErrorCode.invalidData,
      );
      const foreign = Category(
        id: 'e',
        ownerId: 'b',
        name: 'Private',
        type: CategoryType.expense,
      );
      expect(
        (lookup(const Success(foreign)) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      const income = Category(
        id: 'e',
        ownerId: 'a',
        name: 'Income',
        type: CategoryType.income,
      );
      expect(
        (lookup(const Success(income)) as Failure).code,
        DomainErrorCode.transactionCategoryTypeMismatch,
      );
      const own = Category(
        id: 'e',
        ownerId: 'a',
        name: 'Expense',
        type: CategoryType.expense,
      );
      expect(
        (lookup(const Success(own)) as Success<Category>).value,
        same(own),
      );
    },
  );
  test(
    'occurrence mapping preserves template fields, uses dueDate and fresh category name',
    () {
      final due = date(7);
      final schedule = RecurringSchedule(
        id: 's',
        ownerId: 'a',
        draft: RecurringDraft(
          frequency: RecurringFrequency.day,
          transaction: TransactionDraft(
            type: TransactionType.expense,
            amount: 123,
            categoryId: 'e',
            categoryName: 'Old',
            transactionDate: due,
            note: '  Tiền điện\n ',
          ),
        ),
      );
      const category = Category(
        id: 'e',
        ownerId: 'a',
        name: 'Tên mới',
        type: CategoryType.expense,
      );
      final result = buildRecurringOccurrenceTransaction(schedule, category);
      expect(result.type, TransactionType.expense);
      expect(result.amount, 123);
      expect(result.categoryId, 'e');
      expect(result.categoryName, 'Tên mới');
      expect(result.transactionDate, due);
      expect(result.note, '  Tiền điện\n ');
    },
  );
}
