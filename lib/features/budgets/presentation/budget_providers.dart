import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../data/firestore_budget_repository.dart';
import '../domain/budget.dart';
import '../domain/budget_repository.dart';
import '../domain/budget_use_cases.dart';

final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => FirestoreBudgetRepository(
    ref.watch(firestoreProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final saveBudgetUseCaseProvider = Provider(
  (ref) => SaveBudgetUseCase(
    ref.watch(budgetRepositoryProvider),
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final deleteBudgetUseCaseProvider = Provider(
  (ref) => DeleteBudgetUseCase(
    ref.watch(budgetRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getBudgetProgressUseCaseProvider = Provider(
  (ref) => GetBudgetProgressUseCase(
    ref.watch(budgetRepositoryProvider),
    ref.watch(transactionRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final budgetsProvider = StreamProvider.autoDispose<DomainResult<List<Budget>>>((
  ref,
) {
  final uid = ref.watch(
    authStateProvider.select((value) => value.asData?.value?.id),
  );
  if (uid == null) {
    return Stream.value(const Failure(DomainErrorCode.unauthenticated));
  }
  return ref.watch(budgetRepositoryProvider).watchAll().map((result) {
    if (ref.read(authRepositoryProvider).currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (result is Success<List<Budget>>) {
      for (final budget in result.value) {
        if (budget.ownerId != uid) {
          return const Failure(DomainErrorCode.permissionDenied);
        }
      }
    }
    return result;
  });
});

/// Derived from full snapshots. No persisted spent value or accumulating list.
final budgetProgressProvider =
    Provider.autoDispose<AsyncValue<DomainResult<List<BudgetProgress>>>>((ref) {
      final budgets = ref.watch(budgetsProvider);
      final financial = ref.watch(financialTransactionsSnapshotProvider);
      final tracking = ref.watch(getBudgetProgressUseCaseProvider);
      return budgets.when(
        skipLoadingOnReload: false,
        skipLoadingOnRefresh: false,
        loading: () => const AsyncLoading(),
        error: (error, stack) => AsyncError(error, stack),
        data: (budgetResult) {
          if (budgetResult is Failure<List<Budget>>) {
            return AsyncData(Failure(budgetResult.code));
          }
          return financial.when(
            skipLoadingOnReload: false,
            skipLoadingOnRefresh: false,
            loading: () => const AsyncLoading(),
            error: (error, stack) => AsyncError(error, stack),
            data: (transactionResult) {
              if (transactionResult is Failure<List<FinancialTransaction>>) {
                return AsyncData(Failure(transactionResult.code));
              }
              return AsyncData(
                tracking.calculate(
                  (budgetResult as Success<List<Budget>>).value,
                  (transactionResult as Success<List<FinancialTransaction>>)
                      .value,
                ),
              );
            },
          );
        },
      );
    });
