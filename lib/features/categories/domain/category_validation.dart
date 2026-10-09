import '../../../core/errors/domain_result.dart';
import 'category.dart';

DomainResult<String> validateCategoryName(String name) {
  final normalized = name.trim();
  if (normalized.isEmpty) {
    return const Failure(DomainErrorCode.categoryNameRequired);
  }
  return Success(normalized);
}

DomainResult<CategoryType> validateCategoryType(String? type) {
  switch (type) {
    case 'income':
      return const Success(CategoryType.income);
    case 'expense':
      return const Success(CategoryType.expense);
    default:
      return const Failure(DomainErrorCode.invalidCategoryType);
  }
}
