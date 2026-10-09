import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import 'budget.dart';

DomainResult<BudgetScope> validateBudgetScopeType(String? value) {
  if (value == null) return const Failure(DomainErrorCode.budgetScopeRequired);
  if (value.isEmpty) return const Failure(DomainErrorCode.budgetScopeRequired);
  switch (value) {
    case 'allExpenses':
      return const Success(BudgetScope.allExpenses);
    case 'category':
      return const Success(BudgetScope.category);
    default:
      return const Failure(DomainErrorCode.invalidBudgetScope);
  }
}

DomainResult<BudgetScopeSelection> validateBudgetScopeSelection(
  String? value,
  String? categoryId,
) {
  final checked = validateBudgetScopeType(value);
  if (checked is Failure<BudgetScope>) return Failure(checked.code);
  final scope = (checked as Success<BudgetScope>).value;
  if (scope == BudgetScope.allExpenses) {
    return const Success(BudgetScopeSelection(scope: BudgetScope.allExpenses));
  }
  if (categoryId == null) {
    return const Failure(DomainErrorCode.budgetCategoryRequired);
  }
  if (categoryId.trim().isEmpty) {
    return const Failure(DomainErrorCode.budgetCategoryRequired);
  }
  return Success(BudgetScopeSelection(scope: scope, categoryId: categoryId));
}

DomainResult<BudgetScopeSelection> validateBudgetScope({
  required String? value,
  String? categoryId,
  Category? category,
  required String ownerId,
}) {
  final selected = validateBudgetScopeSelection(value, categoryId);
  if (selected is Failure<BudgetScopeSelection>) return selected;
  final selection = (selected as Success<BudgetScopeSelection>).value;
  if (selection.scope == BudgetScope.allExpenses) return Success(selection);
  if (category == null) {
    return const Failure(DomainErrorCode.budgetCategoryNotFound);
  }
  if (category.ownerId != ownerId) {
    return const Failure(DomainErrorCode.permissionDenied);
  }
  if (category.id != selection.categoryId) {
    return const Failure(DomainErrorCode.invalidData);
  }
  if (category.type != CategoryType.expense) {
    return const Failure(DomainErrorCode.budgetCategoryMustBeExpense);
  }
  return Success(selection);
}

final class BudgetScopeValidator {
  const BudgetScopeValidator();
  DomainResult<BudgetScopeSelection> select(
    String? value,
    String? categoryId,
  ) => validateBudgetScopeSelection(value, categoryId);
  DomainResult<BudgetScopeSelection> validate(
    BudgetScopeSelection selection,
    Category? category,
    String ownerId,
  ) => validateBudgetScope(
    value: selection.scope.name,
    categoryId: selection.categoryId,
    category: category,
    ownerId: ownerId,
  );
}
