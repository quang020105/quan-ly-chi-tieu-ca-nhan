import '../errors/domain_result.dart';

/// Integer VND; bounds explicitly supplied by the project requirements.
DomainResult<int> validateVndAmount(int amount) {
  if (amount < 1) {
    return const Failure(DomainErrorCode.amountBelowMinimum);
  }
  if (amount > 1000000000) {
    return const Failure(DomainErrorCode.amountAboveMaximum);
  }
  return Success(amount);
}
