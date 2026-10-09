import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_filter.dart';
import '../domain/search_transactions_use_case.dart';
import '../domain/validate_transaction_filter_use_case.dart';
import 'transaction_providers.dart';

final validateTransactionFilterUseCaseProvider = Provider(
  (ref) => ValidateTransactionFilterUseCase(
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final searchTransactionsUseCaseProvider = Provider(
  (ref) => SearchTransactionsUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(validateTransactionFilterUseCaseProvider),
    ref.watch(authRepositoryProvider),
  ),
);

/// Each immutable input has its own asynchronous state. The page only observes
/// the current key; an older request can never overwrite the new key's result.
final transactionSearchProvider = FutureProvider.autoDispose
    .family<DomainResult<List<FinancialTransaction>>, TransactionFilterInput>((
      ref,
      input,
    ) {
      ref.watch(financialDataRevisionProvider);
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      return ref.watch(searchTransactionsUseCaseProvider)(input);
    });
