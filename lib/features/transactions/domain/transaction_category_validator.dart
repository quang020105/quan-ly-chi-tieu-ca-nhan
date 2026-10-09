import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import 'financial_transaction.dart';

DomainResult<String> validateTransactionCategorySelection(String? categoryId) {
  if (categoryId == null) {
    return const Failure(DomainErrorCode.transactionCategoryRequired);
  }
  if (categoryId.trim().isEmpty) {
    return const Failure(DomainErrorCode.transactionCategoryRequired);
  }
  return Success(categoryId.trim());
}

DomainResult<Category> validateCategoryForTransaction(
  Category? category,
  String ownerId,
  TransactionType transactionType,
) {
  if (category == null) {
    return const Failure(DomainErrorCode.transactionCategoryNotFound);
  }
  if (category.ownerId != ownerId) {
    return const Failure(DomainErrorCode.permissionDenied);
  }
  switch (transactionType) {
    case TransactionType.income:
      if (category.type != CategoryType.income) {
        return const Failure(DomainErrorCode.transactionCategoryTypeMismatch);
      }
      break;
    case TransactionType.expense:
      if (category.type != CategoryType.expense) {
        return const Failure(DomainErrorCode.transactionCategoryTypeMismatch);
      }
      break;
  }
  return Success(category);
}

final class TransactionCategoryValidator {
  const TransactionCategoryValidator();
  DomainResult<Category> validate(
    Category? category,
    String ownerId,
    TransactionType type,
  ) => validateCategoryForTransaction(category, ownerId, type);
}
