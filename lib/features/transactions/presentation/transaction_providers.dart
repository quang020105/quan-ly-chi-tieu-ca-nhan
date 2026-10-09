import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../data/firestore_transaction_repository.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_repository.dart';
import '../domain/transaction_use_cases.dart';

final transactionClockProvider = Provider<Clock>((ref) => VietnamClock());
final transactionRequestIdProvider = Provider<String Function()>(
  (ref) => const Uuid().v4,
);
final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => FirestoreTransactionRepository(
    ref.watch(firestoreProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
  ),
);
final createTransactionUseCaseProvider = Provider(
  (ref) => CreateTransactionUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
  ),
);
final updateTransactionUseCaseProvider = Provider(
  (ref) => UpdateTransactionUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
  ),
);
final deleteTransactionUseCaseProvider = Provider(
  (ref) => DeleteTransactionUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getTransactionsUseCaseProvider = Provider(
  (ref) => GetTransactionsUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getTransactionUseCaseProvider = Provider(
  (ref) => GetTransactionUseCase(
    ref.watch(transactionRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);

final transactionsProvider =
    StreamProvider.autoDispose<DomainResult<List<FinancialTransaction>>>((ref) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(getTransactionsUseCaseProvider).watch();
    });
final transactionProvider = StreamProvider.autoDispose
    .family<DomainResult<FinancialTransaction>, String>((ref, id) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(getTransactionUseCaseProvider)(id);
    });

final financialDataRevisionProvider =
    NotifierProvider<FinancialDataRevision, int>(FinancialDataRevision.new);

final class FinancialDataRevision extends Notifier<int> {
  @override
  int build() => 0;
  void changed() => state++;
}

/// Shared server refresh for budget/dashboard; contains only financial transactions.
final financialTransactionsSnapshotProvider =
    FutureProvider.autoDispose<DomainResult<List<FinancialTransaction>>>((ref) {
      ref.watch(financialDataRevisionProvider);
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      return ref.watch(getTransactionsUseCaseProvider)();
    });
