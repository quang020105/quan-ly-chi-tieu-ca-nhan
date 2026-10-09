import '../../../core/time/calendar_date.dart';

final class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    this.deadline,
  });
  final String id;
  final String ownerId;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final CalendarDate? deadline;
}

/// Editable fields only; ownership and accumulated money cannot come from a form.
final class SavingsGoalDraft {
  const SavingsGoalDraft({
    required this.name,
    required this.targetAmount,
    this.deadline,
  });
  final String name;
  final int targetAmount;
  final CalendarDate? deadline;
}
