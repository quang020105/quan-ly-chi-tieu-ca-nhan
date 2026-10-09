import 'savings_contribution.dart';
import 'savings_goal.dart';
import 'savings_progress.dart';

int calculateSavedAmount(Iterable<int> amounts) {
  if (amounts.isEmpty) {
    return 0;
  }
  var total = 0;
  for (final amount in amounts) {
    total += amount;
  }
  return total;
}

final class SavingsProgressCalculator {
  const SavingsProgressCalculator();

  GoalProgress calculate(
    SavingsGoal goal,
    List<SavingsContribution> contributions,
  ) {
    final saved = calculateSavedAmount(
      contributions.map((entry) => entry.amount),
    );
    return GoalProgress(
      savedAmount: saved,
      progressPercent: calculateSavingsProgress(
        savedAmount: saved,
        targetAmount: goal.targetAmount,
      ),
      contributions: List.unmodifiable(contributions),
    );
  }
}
