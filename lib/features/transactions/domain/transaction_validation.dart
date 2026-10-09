import '../../../core/errors/domain_result.dart';
import '../../../core/utils/money_validation.dart';

DomainResult<int> validateTransactionAmount(Object? raw) {
  if (raw == null) {
    return const Failure(DomainErrorCode.transactionAmountRequired);
  }
  if (raw is int) {
    return validateVndAmount(raw);
  }
  if (raw is! String) {
    return const Failure(DomainErrorCode.transactionAmountNotInteger);
  }
  final value = raw.trim();
  if (value.isEmpty) {
    return const Failure(DomainErrorCode.transactionAmountRequired);
  }
  final amount = int.tryParse(value, radix: 10);
  if (amount == null) {
    return const Failure(DomainErrorCode.transactionAmountNotInteger);
  }
  return validateVndAmount(amount);
}

final class TransactionAmountValidator {
  const TransactionAmountValidator();
  DomainResult<int> validate(Object? raw) => validateTransactionAmount(raw);
}
