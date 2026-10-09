import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../data/firestore_savings_contribution_repository.dart';
import '../domain/add_contribution_use_case.dart';
import '../domain/get_goal_progress_use_case.dart';
import '../domain/savings_contribution.dart';
import '../domain/savings_contribution_repository.dart';
import '../domain/savings_progress_calculator.dart';
import '../data/firestore_savings_goal_repository.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_goal_repository.dart';
import '../domain/savings_goal_use_cases.dart';

final savingsGoalRepositoryProvider = Provider<SavingsGoalRepository>(
  (ref) => FirestoreSavingsGoalRepository(
    ref.watch(firestoreProvider),
    ref.watch(authRepositoryProvider),
  ),
);

final savingsClockProvider = Provider<Clock>((ref) => VietnamClock());
final savingsContributionRepositoryProvider =
    Provider<SavingsContributionRepository>(
      (ref) => FirestoreSavingsContributionRepository(
        ref.watch(firestoreProvider),
        ref.watch(authRepositoryProvider),
      ),
    );
final addContributionUseCaseProvider = Provider(
  (ref) => AddContributionUseCase(
    ref.watch(savingsContributionRepositoryProvider),
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
    ref.watch(savingsClockProvider),
  ),
);
final getGoalProgressUseCaseProvider = Provider(
  (ref) => GetGoalProgressUseCase(
    ref.watch(savingsContributionRepositoryProvider),
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
    const SavingsProgressCalculator(),
  ),
);

final goalContributionsProvider = StreamProvider.autoDispose
    .family<DomainResult<List<SavingsContribution>>, String>((ref, id) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(savingsContributionRepositoryProvider).watchForGoal(id);
    });

final goalProgressProvider = Provider.autoDispose
    .family<AsyncValue<DomainResult<GoalProgress>>, String>((ref, id) {
      final goal = ref.watch(savingsGoalProvider(id));
      final contributions = ref.watch(goalContributionsProvider(id));
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return const AsyncData(Failure(DomainErrorCode.unauthenticated));
      }
      if (goal.isLoading || contributions.isLoading) {
        return const AsyncLoading();
      }
      if (goal.hasError || contributions.hasError) {
        return const AsyncData(Failure(DomainErrorCode.unknown));
      }
      final goalResult = goal.asData!.value;
      if (goalResult is Failure<SavingsGoal>) {
        return AsyncData(Failure(goalResult.code));
      }
      final entriesResult = contributions.asData!.value;
      if (entriesResult is Failure<List<SavingsContribution>>) {
        return AsyncData(Failure(entriesResult.code));
      }
      return AsyncData(
        ref
            .watch(getGoalProgressUseCaseProvider)
            .fromData(
              uid,
              (goalResult as Success<SavingsGoal>).value,
              (entriesResult as Success<List<SavingsContribution>>).value,
            ),
      );
    });
final createSavingsGoalUseCaseProvider = Provider(
  (ref) => CreateSavingsGoalUseCase(
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final updateSavingsGoalUseCaseProvider = Provider(
  (ref) => UpdateSavingsGoalUseCase(
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final deleteSavingsGoalUseCaseProvider = Provider(
  (ref) => DeleteSavingsGoalUseCase(
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getSavingsGoalsUseCaseProvider = Provider(
  (ref) => GetSavingsGoalsUseCase(
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getSavingsGoalUseCaseProvider = Provider(
  (ref) => GetSavingsGoalUseCase(
    ref.watch(savingsGoalRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);

final savingsGoalsProvider =
    StreamProvider.autoDispose<DomainResult<List<SavingsGoal>>>((ref) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(getSavingsGoalsUseCaseProvider)();
    });

final savingsGoalProvider = StreamProvider.autoDispose
    .family<DomainResult<SavingsGoal>, String>((ref, id) {
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(getSavingsGoalUseCaseProvider)(id);
    });
