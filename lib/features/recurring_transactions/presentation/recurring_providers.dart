import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../transactions/presentation/transaction_providers.dart';
import '../data/firestore_recurring_repository.dart';
import '../domain/recurring_repository.dart';
import '../domain/recurring_schedule.dart';
import '../domain/recurring_transaction_processor.dart';
import '../domain/recurring_use_cases.dart';
import '../domain/recurring_date_calculator.dart';

final recurringDatePolicyProvider = Provider<DateRecurrencePolicy>(
  (ref) => const ClampToMonthEndPolicy(),
);
final recurringDateCalculatorProvider = Provider(
  (ref) =>
      RecurringDateCalculator(policy: ref.watch(recurringDatePolicyProvider)),
);

final firestoreRecurringRepositoryProvider = Provider(
  (ref) => FirestoreRecurringRepository(
    ref.watch(firestoreProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
    dates: ref.watch(recurringDateCalculatorProvider),
  ),
);
final recurringScheduleRepositoryProvider =
    Provider<RecurringScheduleRepository>(
      (ref) => ref.watch(firestoreRecurringRepositoryProvider),
    );
final recurringOccurrenceRepositoryProvider =
    Provider<RecurringOccurrenceRepository>(
      (ref) => ref.watch(firestoreRecurringRepositoryProvider),
    );
final recurringProcessorProvider = Provider(
  (ref) => RecurringTransactionProcessor(
    ref.watch(recurringScheduleRepositoryProvider),
    ref.watch(recurringOccurrenceRepositoryProvider),
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(transactionClockProvider),
    dates: ref.watch(recurringDateCalculatorProvider),
  ),
);

/// Injectable boundary for app lifecycle tests without Firebase/platform setup.
final recurringRunProvider =
    Provider<Future<DomainResult<RecurringProcessingReport>> Function()>(
      (ref) =>
          () => ref.read(recurringProcessorProvider).processDue(),
    );
final saveRecurringUseCaseProvider = Provider(
  (ref) => SaveRecurringScheduleUseCase(
    ref.watch(recurringScheduleRepositoryProvider),
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final changeRecurringStatusUseCaseProvider = Provider(
  (ref) => ChangeRecurringStatusUseCase(
    ref.watch(recurringScheduleRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final deleteRecurringUseCaseProvider = Provider(
  (ref) => DeleteRecurringScheduleUseCase(
    ref.watch(recurringScheduleRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final recurringSchedulesProvider =
    StreamProvider.autoDispose<DomainResult<List<RecurringSchedule>>>((ref) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(recurringScheduleRepositoryProvider).watchAll().map((
        result,
      ) {
        if (ref.read(authRepositoryProvider).currentUser?.id != uid) {
          return const Failure(DomainErrorCode.unauthenticated);
        }
        if (result is Success<List<RecurringSchedule>>) {
          for (final item in result.value) {
            if (item.ownerId != uid) {
              return const Failure(DomainErrorCode.permissionDenied);
            }
          }
        }
        return result;
      });
    });
