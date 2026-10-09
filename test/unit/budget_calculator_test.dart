import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_period_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_scope_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_validation.dart';

FinancialTransaction record(
  String id, {
  String owner = 'user-a',
  TransactionType type = TransactionType.expense,
  int month = 10,
  int year = 2026,
  String category = 'e',
  int amount = 100,
}) => FinancialTransaction(
  id: id,
  ownerId: owner,
  requestId: id,
  draft: TransactionDraft(
    type: type,
    amount: amount,
    categoryId: category,
    transactionDate:
        (CalendarDate.create(year, month, 8) as Success<CalendarDate>).value,
    note: '',
  ),
);
void main() {
  for (final value in [0, 1, 1000000000, 1000000001]) {
    test('limit $value as integer and raw string', () {
      for (final input in [value, '$value']) {
        final result = validateBudgetLimit(input);
        if (value == 0) {
          expect((result as Failure).code, DomainErrorCode.amountBelowMinimum);
        } else if (value > 1000000000) {
          expect((result as Failure).code, DomainErrorCode.amountAboveMaximum);
        } else {
          expect((result as Success).value, value);
        }
      }
    });
  }
  test(
    'limit required, negative, malformed, decimal and wrong runtime type',
    () {
      for (final input in [null, '', ' ', -1, 'abc', '1.5', 1.0, true]) {
        expect(
          const BudgetLimitValidator().validate(input),
          isA<Failure<int>>(),
        );
      }
    },
  );
  final boundaries = <int, BudgetStatus>{
    799999: BudgetStatus.normal,
    800000: BudgetStatus.nearLimit,
    999999: BudgetStatus.nearLimit,
    1000000: BudgetStatus.exhausted,
    1000001: BudgetStatus.exceeded,
  };
  for (final entry in boundaries.entries) {
    test('spent ${entry.key} has exact status ${entry.value}', () {
      expect(calculateBudgetStatus(1000000, entry.key), entry.value);
      expect(calculateRemaining(1000000, entry.key), 1000000 - entry.key);
      expect(
        calculateUsagePercentage(1000000, entry.key),
        closeTo(entry.key / 1000000 * 100, 0.0000001),
      );
    });
  }
  test('0%, 80%, 100%, overrun retain formulas and negative remaining', () {
    expect(calculateUsagePercentage(1, 0), 0);
    expect(calculateBudgetStatus(1, 0), BudgetStatus.normal);
    expect(calculateUsagePercentage(100, 80), 80);
    expect(calculateUsagePercentage(100, 100), 100);
    expect(calculateUsagePercentage(100, 200), 200);
    expect(calculateRemaining(100, 200), -100);
  });
  test('period validity has no past/current/future restriction', () {
    for (final year in [2000, 2026, 2099]) {
      for (final month in [1, 12]) {
        expect(validateBudgetPeriod(month, year), isA<Success<BudgetPeriod>>());
      }
    }
    for (final month in [null, '', 0, 13, -1, 1.5, '1.5']) {
      expect(validateBudgetPeriod(month, 2026), isA<Failure<BudgetPeriod>>());
    }
    for (final year in [null, '', 'abc', 2026.5, '2026.5', 999999999]) {
      expect(validateBudgetPeriod(10, year), isA<Failure<BudgetPeriod>>());
    }
    expect(validateBudgetPeriod('10', '2026'), isA<Success<BudgetPeriod>>());
  });
  test('calendar support boundaries, not a business year range', () {
    expect(validateBudgetPeriod(5, -271821), isA<Success<BudgetPeriod>>());
    expect(validateBudgetPeriod(4, -271821), isA<Failure<BudgetPeriod>>());
    expect(validateBudgetPeriod(9, 275760), isA<Success<BudgetPeriod>>());
    expect(validateBudgetPeriod(10, 275760), isA<Failure<BudgetPeriod>>());
  });
  test('scope required and only all expenses/category', () {
    for (final scope in [null, '', 'income', 'other']) {
      expect(
        validateBudgetScope(value: scope, ownerId: 'user-a'),
        isA<Failure<BudgetScopeSelection>>(),
      );
    }
    expect(
      validateBudgetScope(value: 'allExpenses', ownerId: 'user-a'),
      isA<Success<BudgetScopeSelection>>(),
    );
    expect(
      validateBudgetScope(value: 'category', ownerId: 'user-a'),
      isA<Failure<BudgetScopeSelection>>(),
    );
    expect(
      validateBudgetScope(
        value: 'category',
        categoryId: ' ',
        ownerId: 'user-a',
      ),
      isA<Failure<BudgetScopeSelection>>(),
    );
    expect(
      validateBudgetScope(
        value: 'category',
        categoryId: 'e',
        ownerId: 'user-a',
      ),
      isA<Failure<BudgetScopeSelection>>(),
    );
  });
  test('category exists, correct id, own and expense', () {
    const own = Category(
      id: 'e',
      ownerId: 'user-a',
      name: 'Điện',
      type: CategoryType.expense,
    );
    const foreign = Category(
      id: 'e',
      ownerId: 'user-b',
      name: 'Other',
      type: CategoryType.expense,
    );
    const income = Category(
      id: 'e',
      ownerId: 'user-a',
      name: 'Salary',
      type: CategoryType.income,
    );
    const wrong = Category(
      id: 'wrong',
      ownerId: 'user-a',
      name: 'Wrong',
      type: CategoryType.expense,
    );
    expect(
      validateBudgetScope(
        value: 'category',
        categoryId: 'e',
        category: own,
        ownerId: 'user-a',
      ),
      isA<Success<BudgetScopeSelection>>(),
    );
    expect(
      (validateBudgetScope(
                value: 'category',
                categoryId: 'e',
                category: foreign,
                ownerId: 'user-a',
              )
              as Failure)
          .code,
      DomainErrorCode.permissionDenied,
    );
    expect(
      (validateBudgetScope(
                value: 'category',
                categoryId: 'e',
                category: income,
                ownerId: 'user-a',
              )
              as Failure)
          .code,
      DomainErrorCode.budgetCategoryMustBeExpense,
    );
    expect(
      (validateBudgetScope(
                value: 'category',
                categoryId: 'e',
                category: wrong,
                ownerId: 'user-a',
              )
              as Failure)
          .code,
      DomainErrorCode.invalidData,
    );
  });
  int spent(
    List<FinancialTransaction> transactions, {
    BudgetScopeSelection selection = const BudgetScopeSelection(
      scope: BudgetScope.allExpenses,
    ),
  }) => calculateSpent(
    transactions: transactions,
    ownerId: 'user-a',
    period: const BudgetPeriod(month: 10, year: 2026),
    selection: selection,
  );
  final excluded = <String, FinancialTransaction>{
    'income': record('x', type: TransactionType.income),
    'other user': record('x', owner: 'user-b'),
    'other month': record('x', month: 9),
    'other year': record('x', year: 2025),
    'invalid zero expense': record('x', amount: 0),
    'invalid negative expense': record('x', amount: -1),
  };
  for (final entry in excluded.entries) {
    test('${entry.key} does not count', () {
      expect(spent([entry.value]), 0);
    });
  }
  test(
    'category excludes other category; all scope accepts all valid expenses',
    () {
      final transactions = [
        record('e', amount: 600),
        record('food', category: 'food', amount: 400),
      ];
      expect(spent(transactions), 1000);
      expect(
        spent(
          transactions,
          selection: const BudgetScopeSelection(
            scope: BudgetScope.category,
            categoryId: 'e',
          ),
        ),
        600,
      );
    },
  );
  test(
    'duplicate ids count once; excluded user cannot shadow the own record',
    () {
      final own = record('e');
      expect(spent([record('e', owner: 'user-b'), own, own]), 100);
    },
  );
  test(
    'calculator reloads fresh totals without accumulating previous results',
    () {
      const budget = Budget(
        id: 'b',
        ownerId: 'user-a',
        draft: BudgetDraft(
          period: BudgetPeriod(month: 10, year: 2026),
          selection: BudgetScopeSelection(scope: BudgetScope.allExpenses),
          limitAmount: 100,
        ),
      );
      const calculator = BudgetCalculator();
      expect(calculator.calculate(budget, [record('x', amount: 50)]).spent, 50);
      expect(calculator.calculate(budget, [record('x', amount: 50)]).spent, 50);
      expect(calculator.calculate(budget, []).spent, 0);
    },
  );
}
