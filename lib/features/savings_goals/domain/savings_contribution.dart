final class SavingsContribution {
  const SavingsContribution({
    required this.id,
    required this.goalId,
    required this.ownerId,
    required this.amount,
    this.createdAt,
  });
  final String id;
  final String goalId;
  final String ownerId;
  final int amount;
  final DateTime? createdAt;
}

final class GoalProgress {
  const GoalProgress({
    required this.savedAmount,
    required this.progressPercent,
    required this.contributions,
  });
  final int savedAmount;
  final double progressPercent;
  final List<SavingsContribution> contributions;
}
