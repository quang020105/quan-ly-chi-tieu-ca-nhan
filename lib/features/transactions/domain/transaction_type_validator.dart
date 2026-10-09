import '../../../core/errors/domain_result.dart';
import 'financial_transaction.dart';

DomainResult<TransactionType> validateTransactionType(String? type) {
  if (type == null) {
    return const Failure(DomainErrorCode.transactionTypeRequired);
  }
  if (type.isEmpty) {
    return const Failure(DomainErrorCode.transactionTypeRequired);
  }
  switch (type) {
    case 'income':
      return const Success(TransactionType.income);
    case 'expense':
      return const Success(TransactionType.expense);
    default:
      return const Failure(DomainErrorCode.invalidTransactionType);
  }
}
