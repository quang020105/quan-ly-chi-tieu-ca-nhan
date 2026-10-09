import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category_repository.dart';
import '../../transactions/domain/transaction_filter.dart';
import '../../transactions/domain/validate_transaction_filter_use_case.dart';
import 'report_models.dart';

DomainResult<ReportFormat> validateReportFormat(String? raw) {
  switch (raw) {
    case 'csv':
      return const Success(ReportFormat.csv);
    case 'pdf':
      return const Success(ReportFormat.pdf);
    default:
      return const Failure(DomainErrorCode.invalidReportFormat);
  }
}

/// Pure validation of report fields. Authentication/category lookup are kept
/// in ReportFilterValidator; no repository or mutable session is read here.
DomainResult<ReportFilter> validateReportFilter(ReportInput input) {
  if (input.fromDate == null) {
    return const Failure(DomainErrorCode.reportDateRangeRequired);
  }
  if (input.fromDate!.trim().isEmpty) {
    return const Failure(DomainErrorCode.reportDateRangeRequired);
  }
  if (input.toDate == null) {
    return const Failure(DomainErrorCode.reportDateRangeRequired);
  }
  if (input.toDate!.trim().isEmpty) {
    return const Failure(DomainErrorCode.reportDateRangeRequired);
  }
  final format = validateReportFormat(input.format);
  if (format is Failure<ReportFormat>) {
    return Failure(format.code);
  }
  final checked = validateTransactionFilterFields(
    TransactionFilterInput(
      fromDate: input.fromDate,
      toDate: input.toDate,
      transactionType: input.transactionType,
      categoryId: input.categoryId,
    ),
  );
  if (checked is Failure<TransactionFilter>) {
    return Failure(checked.code);
  }
  final filter = (checked as Success<TransactionFilter>).value;
  return Success(
    ReportFilter(
      fromDate: filter.fromDate!,
      toDate: filter.toDate!,
      transactionType: filter.transactionType,
      categoryId: filter.categoryId,
      format: (format as Success<ReportFormat>).value,
    ),
  );
}

final class ReportFilterValidator {
  const ReportFilterValidator(this.categories, this.session);
  final CategoryRepository categories;
  final AuthSession session;
  Future<DomainResult<ReportFilter>> validate(ReportInput input) async {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final checked = validateReportFilter(input);
    if (checked is Failure<ReportFilter>) {
      return Failure(checked.code);
    }
    final filter = (checked as Success<ReportFilter>).value;
    final selection =
        await ValidateTransactionFilterUseCase(
          categories,
          session,
        ).validateSelection(
          uid,
          TransactionFilter(
            fromDate: filter.fromDate,
            toDate: filter.toDate,
            transactionType: filter.transactionType,
            categoryId: filter.categoryId,
          ),
        );
    if (selection is Failure<TransactionFilter>) {
      return Failure(selection.code);
    }
    return Success(filter);
  }
}
