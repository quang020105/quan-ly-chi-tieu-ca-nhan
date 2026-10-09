import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../../core/utils/request_id.dart';
import 'contribution_validation.dart';
import 'savings_contribution_repository.dart';
import 'savings_goal.dart';
import 'savings_goal_repository.dart';

final class AddContributionUseCase {
  const AddContributionUseCase(
    this.repository,
    this.goals,
    this.session,
    this.clock,
  );
  final SavingsContributionRepository repository;
  final SavingsGoalRepository goals;
  final AuthSession session;
  final Clock clock;

  Future<DomainResult<void>> call({
    required String goalId,
    required Object? amount,
    String? requestId,
  }) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (requestId != null) {
      final key = validateDocumentRequestId(requestId);
      if (key is Failure<String>) return Failure(key.code);
    }
    final checked = validateContributionAmount(amount);
    if (checked is Failure<int>) return Failure(checked.code);
    final result = await goals.get(goalId);
    if (result is Failure<SavingsGoal>) return Failure(result.code);
    final goal = (result as Success<SavingsGoal>).value;
    if (!canContributeToGoal(uid, goal.ownerId)) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.add(
      goalId: goalId,
      amount: (checked as Success<int>).value,
      createdAt: clock.now(),
      requestId: requestId,
    );
  }
}
