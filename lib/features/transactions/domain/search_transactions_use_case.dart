import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import 'financial_transaction.dart';
import 'transaction_filter.dart';
import 'transaction_filter_predicates.dart';
import 'transaction_repository.dart';
import 'validate_transaction_filter_use_case.dart';

final class SearchTransactionsUseCase {
  const SearchTransactionsUseCase(
    this.repository,
    this.validation,
    this.session,
  );
  final TransactionRepository repository;
  final ValidateTransactionFilterUseCase validation;
  final AuthSession session;

  Future<DomainResult<List<FinancialTransaction>>> call(
    TransactionFilterInput input,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final checked = await validation(input);
    if (checked is Failure<TransactionFilter>) return Failure(checked.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final result = await repository.getAll();
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (result is Failure<List<FinancialTransaction>>) {
      return Failure(result.code);
    }
    final filter = (checked as Success<TransactionFilter>).value;
    final found = <FinancialTransaction>[];
    for (final item in (result as Success<List<FinancialTransaction>>).value) {
      if (item.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
      if (!matchesKeyword(item.draft.note, filter.keyword)) continue;
      if (!matchesDate(
        item.draft.transactionDate,
        filter.fromDate,
        filter.toDate,
      )) {
        continue;
      }
      if (!matchesType(item.draft.type, filter.transactionType)) continue;
      if (!matchesCategory(item.draft.categoryId, filter.categoryId)) continue;
      found.add(item);
    }
    return Success(List.unmodifiable(found));
  }
}
