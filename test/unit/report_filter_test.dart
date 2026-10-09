import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_filter_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/validate_transaction_filter_use_case.dart';

ReportInput input({
  String? from = '2026-10-01',
  String? to = '2026-10-31',
  String? format = 'csv',
  String? type,
  String? category,
}) => ReportInput(
  fromDate: from,
  toDate: to,
  format: format,
  transactionType: type,
  categoryId: category,
);

void main() {
  final invalid = <String, (ReportInput, DomainErrorCode)>{
    'from missing': (
      input(from: null),
      DomainErrorCode.reportDateRangeRequired,
    ),
    'from blank': (
      input(from: ' \t '),
      DomainErrorCode.reportDateRangeRequired,
    ),
    'to missing': (input(to: null), DomainErrorCode.reportDateRangeRequired),
    'to blank': (input(to: ''), DomainErrorCode.reportDateRangeRequired),
    'calendar invalid': (
      input(from: '2026-02-30'),
      DomainErrorCode.invalidDate,
    ),
    'range reversed': (
      input(from: '2026-11-01'),
      DomainErrorCode.reversedDateRange,
    ),
    'type invalid': (
      input(type: 'Income'),
      DomainErrorCode.invalidTransactionType,
    ),
    'format invalid': (
      input(format: 'xls'),
      DomainErrorCode.invalidReportFormat,
    ),
  };
  for (final entry in invalid.entries) {
    test('pure report fields: ${entry.key}', () {
      expect(
        (validateReportFilter(entry.value.$1) as Failure).code,
        entry.value.$2,
      );
    });
  }
  test(
    'validation error precedence is unchanged for multiple invalid fields',
    () {
      expect(
        (validateReportFilter(input(from: null, format: 'xls')) as Failure)
            .code,
        DomainErrorCode.reportDateRangeRequired,
      );
      expect(
        (validateReportFilter(input(from: 'bad', to: null)) as Failure).code,
        DomainErrorCode.reportDateRangeRequired,
      );
      expect(
        (validateReportFilter(input(from: 'bad', format: 'xls')) as Failure)
            .code,
        DomainErrorCode.invalidReportFormat,
      );
      expect(
        (validateReportFilter(input(from: '2026-11-01', type: 'bad'))
                as Failure)
            .code,
        DomainErrorCode.reversedDateRange,
      );
    },
  );
  test(
    'same day, optional filters, future ranges and both formats keep existing semantics',
    () {
      for (final format in ['csv', 'pdf']) {
        final filter =
            (validateReportFilter(
                      input(
                        from: '2099-01-01',
                        to: '2099-01-01',
                        format: format,
                      ),
                    )
                    as Success<ReportFilter>)
                .value;
        expect(filter.fromDate, filter.toDate);
        expect(filter.format.name, format);
        expect(filter.categoryId, isNull);
        expect(filter.transactionType, isNull);
      }
      final filtered =
          (validateReportFilter(
                    input(type: 'income', category: 'expense-category'),
                  )
                  as Success<ReportFilter>)
              .value;
      expect(filtered.transactionType, TransactionType.income);
      expect(
        filtered.categoryId,
        'expense-category',
      ); // Ownership lookup is a separate step.
    },
  );
  test(
    'filter category preserves typed storage errors and owner-before-id precedence',
    () {
      for (final code in [
        DomainErrorCode.notFound,
        DomainErrorCode.networkFailure,
        DomainErrorCode.permissionDenied,
      ]) {
        final result =
            validateTransactionFilterCategory(
                  result: Failure<Category>(code),
                  categoryId: 'c',
                  ownerId: 'a',
                )
                as Failure;
        expect(
          result.code,
          code == DomainErrorCode.notFound
              ? DomainErrorCode.transactionCategoryNotFound
              : code,
        );
      }
      const foreign = Category(
        id: 'wrong',
        ownerId: 'b',
        name: 'Private',
        type: CategoryType.expense,
      );
      expect(
        (validateTransactionFilterCategory(
                  result: const Success(foreign),
                  categoryId: 'c',
                  ownerId: 'a',
                )
                as Failure)
            .code,
        DomainErrorCode.permissionDenied,
      );
      const wrongId = Category(
        id: 'wrong',
        ownerId: 'a',
        name: 'Owned',
        type: CategoryType.expense,
      );
      expect(
        (validateTransactionFilterCategory(
                  result: const Success(wrongId),
                  categoryId: 'c',
                  ownerId: 'a',
                )
                as Failure)
            .code,
        DomainErrorCode.invalidData,
      );
      const own = Category(
        id: 'c',
        ownerId: 'a',
        name: 'Owned',
        type: CategoryType.expense,
      );
      expect(
        (validateTransactionFilterCategory(
                  result: const Success(own),
                  categoryId: 'c',
                  ownerId: 'a',
                )
                as Success<Category>)
            .value,
        same(own),
      );
    },
  );
}
