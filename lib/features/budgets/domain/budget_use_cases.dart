import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_repository.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_repository.dart';
import '../../transactions/domain/transaction_request_validation.dart';
import '../../transactions/domain/transaction_use_cases.dart';
import 'budget.dart';
import 'budget_calculator.dart';
import 'budget_period_validator.dart';
import 'budget_repository.dart';
import 'budget_scope_validator.dart';
import 'budget_validation.dart';

final class BudgetFieldsValidator {
  const BudgetFieldsValidator({
    this.limit = const BudgetLimitValidator(),
    this.scope = const BudgetScopeValidator(),
  });
  final BudgetLimitValidator limit;
  final BudgetScopeValidator scope;
  DomainResult<BudgetDraft> validate(BudgetInput input) {
    final period = validateBudgetPeriod(input.month, input.year);
    if (period is Failure<BudgetPeriod>) return Failure(period.code);
    final selection = scope.select(input.scope, input.categoryId);
    if (selection is Failure<BudgetScopeSelection>) {
      return Failure(selection.code);
    }
    final amount = limit.validate(input.limitAmount);
    if (amount is Failure<int>) return Failure(amount.code);
    return Success(
      BudgetDraft(
        period: (period as Success<BudgetPeriod>).value,
        selection: (selection as Success<BudgetScopeSelection>).value,
        limitAmount: (amount as Success<int>).value,
      ),
    );
  }
}

bool sameBudgetDraft(BudgetDraft left, BudgetDraft right) {
  if (left.period.month != right.period.month) return false;
  if (left.period.year != right.period.year) return false;
  if (left.selection.scope != right.selection.scope) return false;
  if (left.selection.categoryId != right.selection.categoryId) return false;
  return left.limitAmount == right.limitAmount;
}

final class SaveBudgetUseCase {
  const SaveBudgetUseCase(
    this.repository,
    this.categories,
    this.session, {
    this.fields = const BudgetFieldsValidator(),
    this.scope = const BudgetScopeValidator(),
  });
  final BudgetRepository repository;
  final CategoryRepository categories;
  final AuthSession session;
  final BudgetFieldsValidator fields;
  final BudgetScopeValidator scope;
  Future<DomainResult<void>> call(
    String id,
    BudgetInput input, {
    bool isUpdate = false,
  }) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final key = validateTransactionRequestId(id);
    if (key is Failure<String>) return Failure(key.code);
    final checked = fields.validate(input);
    if (checked is Failure<BudgetDraft>) return Failure(checked.code);
    final draft = (checked as Success<BudgetDraft>).value;
    String name = '';
    if (draft.selection.scope == BudgetScope.category) {
      final result = await categories.get(draft.selection.categoryId!);
      if (result is Failure<Category>) {
        if (result.code == DomainErrorCode.notFound) {
          return const Failure(DomainErrorCode.budgetCategoryNotFound);
        }
        return Failure(result.code);
      }
      final category = (result as Success<Category>).value;
      final valid = scope.validate(draft.selection, category, uid);
      if (valid is Failure<BudgetScopeSelection>) return Failure(valid.code);
      name = category.name;
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final ready = BudgetDraft(
      period: draft.period,
      selection: draft.selection,
      limitAmount: draft.limitAmount,
      categoryName: name,
    );
    if (isUpdate) return repository.update(id, ready);
    return repository.create(id, ready);
  }
}

final class DeleteBudgetUseCase {
  const DeleteBudgetUseCase(this.repository, this.session);
  final BudgetRepository repository;
  final AuthSession session;
  Future<DomainResult<void>> call(String id) {
    if (session.currentUser == null) {
      return Future.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.delete(id);
  }
}

final class GetBudgetProgressUseCase {
  const GetBudgetProgressUseCase(
    this.repository,
    this.transactions,
    this.session, {
    this.calculator = const BudgetCalculator(),
  });
  final BudgetRepository repository;
  final TransactionRepository transactions;
  final AuthSession session;
  final BudgetCalculator calculator;
  DomainResult<List<BudgetProgress>> calculate(
    List<Budget> budgets,
    List<FinancialTransaction> items,
  ) {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    for (final budget in budgets) {
      if (budget.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    }
    for (final item in items) {
      if (item.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    }
    return Success(
      List.unmodifiable(
        budgets.map((budget) => calculator.calculate(budget, items)),
      ),
    );
  }

  Future<DomainResult<List<BudgetProgress>>> call() async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final budgets = await repository.getAll();
    if (budgets is Failure<List<Budget>>) return Failure(budgets.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final ownBudgets = (budgets as Success<List<Budget>>).value;
    for (final budget in ownBudgets) {
      if (budget.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    }
    final financial = await GetTransactionsUseCase(transactions, session)();
    if (financial is Failure<List<FinancialTransaction>>) {
      return Failure(financial.code);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return calculate(
      ownBudgets,
      (financial as Success<List<FinancialTransaction>>).value,
    );
  }
}
