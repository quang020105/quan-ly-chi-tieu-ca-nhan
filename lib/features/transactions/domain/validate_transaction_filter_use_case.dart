import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_repository.dart';
import 'financial_transaction.dart';
import 'transaction_date_validator.dart';
import 'transaction_filter.dart';
import 'transaction_filter_predicates.dart';
import 'transaction_type_validator.dart';

DomainResult<CalendarDate?> parseOptionalFilterDate(String? raw) {
  if (raw == null) return const Success(null);
  if (raw.trim().isEmpty) return const Success(null);
  final result = parseTransactionDate(raw);
  if (result is Failure<CalendarDate>) return Failure(result.code);
  return Success((result as Success<CalendarDate>).value);
}

/// Pure field validation, separate from session/category repository checks.
DomainResult<TransactionFilter> validateTransactionFilterFields(
  TransactionFilterInput input,
) {
  final from = parseOptionalFilterDate(input.fromDate);
  if (from is Failure<CalendarDate?>) {
    return Failure(from.code);
  }
  final to = parseOptionalFilterDate(input.toDate);
  if (to is Failure<CalendarDate?>) {
    return Failure(to.code);
  }
  final fromDate = (from as Success<CalendarDate?>).value;
  final toDate = (to as Success<CalendarDate?>).value;
  final range = validateDateRange(fromDate, toDate);
  if (range is Failure<void>) {
    return Failure(range.code);
  }
  TransactionType? type;
  if (input.transactionType != null) {
    final checked = validateTransactionType(input.transactionType);
    if (checked is Failure<TransactionType>) {
      return Failure(checked.code);
    }
    type = (checked as Success<TransactionType>).value;
  }
  return Success(
    TransactionFilter(
      keyword: input.keyword,
      fromDate: fromDate,
      toDate: toDate,
      transactionType: type,
      categoryId: input.categoryId,
    ),
  );
}

/// The selected category only has to exist and be owned. Type/category may be
/// contradictory AND filters; that remains valid and can produce no results.
DomainResult<Category> validateTransactionFilterCategory({
  required DomainResult<Category> result,
  required String categoryId,
  required String ownerId,
}) {
  if (result is Failure<Category>) {
    if (result.code == DomainErrorCode.notFound) {
      return const Failure(DomainErrorCode.transactionCategoryNotFound);
    }
    return Failure(result.code);
  }
  final category = (result as Success<Category>).value;
  if (category.ownerId != ownerId) {
    return const Failure(DomainErrorCode.permissionDenied);
  }
  if (category.id != categoryId) {
    return const Failure(DomainErrorCode.invalidData);
  }
  return Success(category);
}

final class ValidateTransactionFilterUseCase {
  const ValidateTransactionFilterUseCase(this.categories, this.session);
  final CategoryRepository categories;
  final AuthSession session;

  Future<DomainResult<TransactionFilter>> call(
    TransactionFilterInput input,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final checked = validateTransactionFilterFields(input);
    if (checked is Failure<TransactionFilter>) {
      return Failure(checked.code);
    }
    return validateSelection(
      uid,
      (checked as Success<TransactionFilter>).value,
    );
  }

  /// Orchestration for already parsed fields. expectedUserId is captured by the
  /// caller from AuthSession, never a form field; checked again after the await.
  Future<DomainResult<TransactionFilter>> validateSelection(
    String expectedUserId,
    TransactionFilter filter,
  ) async {
    if (filter.categoryId != null) {
      final result = await categories.get(filter.categoryId!);
      final checked = validateTransactionFilterCategory(
        result: result,
        categoryId: filter.categoryId!,
        ownerId: expectedUserId,
      );
      if (checked is Failure<Category>) {
        return Failure(checked.code);
      }
    }
    if (session.currentUser?.id != expectedUserId) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return Success(filter);
  }
}
