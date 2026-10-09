/// Percentage achieved, as required: saved / target * 100.
/// Non-positive targets are invalid input; return zero defensively.
double calculateSavingsProgress({
  required int savedAmount,
  required int targetAmount,
}) {
  if (targetAmount <= 0) {
    return 0;
  }
  final progress = savedAmount / targetAmount * 100;
  return progress;
}
