import '../../../core/errors/domain_result.dart';
import 'savings_contribution.dart';

abstract interface class SavingsContributionRepository {
  /// Recheck the goal in the transaction and atomically save history + summary.
  /// Caller retains requestId across network retries; legacy callers may omit it.
  Future<DomainResult<void>> add({
    required String goalId,
    required int amount,
    required DateTime createdAt,
    String? requestId,
  });
  Future<DomainResult<List<SavingsContribution>>> getForGoal(String goalId);
  Stream<DomainResult<List<SavingsContribution>>> watchForGoal(String goalId);
}
