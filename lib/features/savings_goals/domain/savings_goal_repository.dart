import '../../../core/errors/domain_result.dart';
import 'savings_goal.dart';

abstract interface class SavingsGoalRepository {
  /// Owner comes from the repository's AuthSession; new saved amount is zero.
  Future<DomainResult<void>> create(
    SavingsGoalDraft draft, {
    String? requestId,
  });

  /// Preserve saved amount and related contributions.
  Future<DomainResult<void>> update(String id, SavingsGoalDraft draft);

  /// Atomically remove the goal together with all its contribution data.
  Future<DomainResult<void>> delete(String id);
  Future<DomainResult<SavingsGoal>> get(String id);
  Stream<DomainResult<List<SavingsGoal>>> watchAll();
  Stream<DomainResult<SavingsGoal>> watchGoal(String id);
}
