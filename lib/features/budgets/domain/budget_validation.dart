import '../../../core/errors/domain_result.dart';
import '../../../core/utils/money_validation.dart';

DomainResult<int> validateBudgetLimit(Object? raw) {
  if (raw == null) {
    return const Failure(DomainErrorCode.budgetLimitRequired);
  }
  if (raw is int) {
    return validateVndAmount(raw);
  }
  if (raw is! String) {
    return const Failure(DomainErrorCode.budgetLimitNotInteger);
  }
  final value = raw.trim();
  if (value.isEmpty) {
    return const Failure(DomainErrorCode.budgetLimitRequired);
  }
  final amount = int.tryParse(value, radix: 10);
  if (amount == null) {
    return const Failure(DomainErrorCode.budgetLimitNotInteger);
  }
  return validateVndAmount(amount);
}

final class BudgetLimitValidator {
  const BudgetLimitValidator();
  DomainResult<int> validate(Object? raw) => validateBudgetLimit(raw);
}
