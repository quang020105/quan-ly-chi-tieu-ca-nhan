import '../../../core/errors/domain_result.dart';
import 'savings_validation.dart';

MoneyValidationResult validateContributionAmount(Object? raw) {
  final result = validateSavingsTarget(raw);
  if (result is Failure<int>) {
    if (result.code == DomainErrorCode.amountRequired) {
      return const Failure(DomainErrorCode.contributionAmountRequired);
    }
    if (result.code == DomainErrorCode.amountNotInteger) {
      return const Failure(DomainErrorCode.contributionAmountNotInteger);
    }
    return Failure(result.code);
  }
  return result;
}

bool canContributeToGoal(String currentUserId, String goalOwnerId) {
  if (currentUserId != goalOwnerId) {
    return false;
  } else {
    return true;
  }
}
