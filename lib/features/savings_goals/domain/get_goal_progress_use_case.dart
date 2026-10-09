import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import 'contribution_validation.dart';
import 'savings_contribution.dart';
import 'savings_contribution_repository.dart';
import 'savings_goal.dart';
import 'savings_goal_repository.dart';
import 'savings_progress_calculator.dart';

final class GetGoalProgressUseCase {
  const GetGoalProgressUseCase(
    this.repository,
    this.goals,
    this.session,
    this.calculator,
  );
  final SavingsContributionRepository repository;
  final SavingsGoalRepository goals;
  final AuthSession session;
  final SavingsProgressCalculator calculator;

  Future<DomainResult<GoalProgress>> call(String goalId) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final result = await goals.get(goalId);
    if (result is Failure<SavingsGoal>) return Failure(result.code);
    final goal = (result as Success<SavingsGoal>).value;
    if (!canContributeToGoal(uid, goal.ownerId)) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    final entries = await repository.getForGoal(goalId);
    if (entries is Failure<List<SavingsContribution>>) {
      return Failure(entries.code);
    }
    return fromData(
      uid,
      goal,
      (entries as Success<List<SavingsContribution>>).value,
    );
  }

  DomainResult<GoalProgress> fromData(
    String uid,
    SavingsGoal goal,
    List<SavingsContribution> entries,
  ) {
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (!canContributeToGoal(uid, goal.ownerId)) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    for (final entry in entries) {
      if (entry.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
      if (entry.goalId != goal.id) {
        return const Failure(DomainErrorCode.invalidData);
      }
      if (validateContributionAmount(entry.amount) is Failure<int>) {
        return const Failure(DomainErrorCode.invalidData);
      }
    }
    return Success(calculator.calculate(goal, entries));
  }
}
