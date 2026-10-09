import '../../../core/errors/domain_result.dart';
import '../domain/budget.dart';
import '../domain/budget_period_validator.dart';
import '../domain/budget_scope_validator.dart';
import '../domain/budget_validation.dart';

final class BudgetCodec {
  const BudgetCodec();
  Map<String, dynamic> draft(BudgetDraft value) => {
    'month': value.period.month,
    'year': value.period.year,
    'scope': value.selection.scope.name,
    'categoryId': value.selection.categoryId,
    'categoryName': value.categoryName,
    'limitAmount': value.limitAmount,
  };
  Map<String, dynamic> document(String uid, BudgetDraft value) => {
    'ownerId': uid,
    ...draft(value),
  };
  DomainResult<Budget> decode(String id, Map<String, dynamic>? data) {
    if (data == null) return const Failure(DomainErrorCode.notFound);
    final owner = data['ownerId'],
        scope = data['scope'],
        category = data['categoryId'],
        name = data['categoryName'];
    if (owner is! String) return const Failure(DomainErrorCode.invalidData);
    if (scope is! String) return const Failure(DomainErrorCode.invalidData);
    if (name is! String) return const Failure(DomainErrorCode.invalidData);
    if (category != null) {
      if (category is! String) {
        return const Failure(DomainErrorCode.invalidData);
      }
    }
    if (data['month'] is! int) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (data['year'] is! int) return const Failure(DomainErrorCode.invalidData);
    if (data['limitAmount'] is! int) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final period = validateBudgetPeriod(data['month'], data['year']);
    if (period is Failure<BudgetPeriod>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final selection = validateBudgetScopeSelection(scope, category as String?);
    if (selection is Failure<BudgetScopeSelection>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final selected = (selection as Success<BudgetScopeSelection>).value;
    if (selected.categoryId != category) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final amount = validateBudgetLimit(data['limitAmount']);
    if (amount is Failure<int>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    return Success(
      Budget(
        id: id,
        ownerId: owner,
        draft: BudgetDraft(
          period: (period as Success<BudgetPeriod>).value,
          selection: selected,
          limitAmount: (amount as Success<int>).value,
          categoryName: name,
        ),
      ),
    );
  }
}
