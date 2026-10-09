import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_filter_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';

CalendarDate date(int day, {int month = 10, int year = 2026}) =>
    (CalendarDate.create(year, month, day) as Success<CalendarDate>).value;
FinancialTransaction record(
  String id,
  int amount, {
  TransactionType type = TransactionType.expense,
  String owner = 'user-a',
  int day = 8,
  int month = 10,
  int year = 2026,
  String category = 'food',
  String name = 'Food',
}) => FinancialTransaction(
  id: id,
  ownerId: owner,
  requestId: id,
  draft: TransactionDraft(
    type: type,
    amount: amount,
    categoryId: category,
    categoryName: name,
    transactionDate: date(day, month: month, year: year),
    note: '',
  ),
);
void main() {
  final period = DashboardPeriod(from: date(1), to: date(31));
  final data = [
    record('i1', 1000, type: TransactionType.income, day: 1),
    record('i2', 500, type: TransactionType.income, day: 31),
    record('e1', 300, day: 1),
    record('e2', 200, category: 'utilities', name: 'Điện', day: 15),
    record('e3', 100, day: 31),
    record('prev', 400, month: 9, day: 15),
    record('outside', 999, month: 11),
    record('other-income', 9999, owner: 'user-b', type: TransactionType.income),
    record('other-expense', 9999, owner: 'user-b'),
    record('invalid', 0),
  ];
  test(
    'public selection preserves owner/date/type eligibility and deduplicates per call',
    () {
      final expense = selectDashboardTransactions(
        transactions: [...data, ...data],
        ownerId: 'user-a',
        period: period,
        type: TransactionType.expense,
      ).toList();
      expect(expense.map((t) => t.id), ['e1', 'e2', 'e3']);
      expect(expense.map((t) => t.draft.amount), [300, 200, 100]);
      final income = selectDashboardTransactions(
        transactions: data,
        ownerId: 'user-a',
        period: period,
        type: TransactionType.income,
      ).toList();
      expect(income.map((t) => t.id), ['i1', 'i2']);
    },
  );
  test(
    'fixed total income excludes expenses, other user and outside range',
    () {
      expect(
        calculateTotalIncome(
          transactions: data,
          ownerId: 'user-a',
          period: period,
        ),
        1500,
      );
      expect(
        calculateTotalIncome(
          transactions: [],
          ownerId: 'user-a',
          period: period,
        ),
        0,
      );
    },
  );
  test(
    'fixed total expense excludes income, other user, outside and invalid amount',
    () {
      expect(
        calculateTotalExpense(
          transactions: data,
          ownerId: 'user-a',
          period: period,
        ),
        600,
      );
      expect(
        calculateTotalExpense(
          transactions: [],
          ownerId: 'user-a',
          period: period,
        ),
        0,
      );
    },
  );
  test('range includes both endpoints and from equals to', () {
    final oneDay = DashboardPeriod(from: date(1), to: date(1));
    expect(
      calculateTotalIncome(
        transactions: data,
        ownerId: 'user-a',
        period: oneDay,
      ),
      1000,
    );
    expect(
      calculateTotalExpense(
        transactions: data,
        ownerId: 'user-a',
        period: oneDay,
      ),
      300,
    );
    final span = DashboardPeriod(from: date(15, month: 9), to: date(1));
    expect(
      calculateTotalExpense(
        transactions: data,
        ownerId: 'user-a',
        period: span,
      ),
      700,
    );
  });
  test('difference positive, zero and negative is preserved', () {
    expect(calculateDifference(1500, 600), 900);
    expect(calculateDifference(100, 100), 0);
    expect(calculateDifference(100, 600), -500);
  });
  test('category grouping and share use expense total as denominator', () {
    final groups = groupExpensesByCategory(
      transactions: data,
      ownerId: 'user-a',
      period: period,
    );
    expect(groups.map((group) => group.categoryId), ['food', 'utilities']);
    expect(groups.map((group) => group.amount), [400, 200]);
    expect(groups.first.share, closeTo(400 / 600 * 100, 0.000001));
    expect(groups.last.share, closeTo(200 / 600 * 100, 0.000001));
    expect(
      groups.fold<double>(0, (sum, group) => sum + group.share),
      closeTo(100, 0.000001),
    );
  });
  test('group by id, even when categories have the same display name', () {
    final groups = groupExpensesByCategory(
      transactions: [
        record('a', 50, category: 'a', name: 'Same'),
        record('b', 50, category: 'b', name: 'Same'),
      ],
      ownerId: 'user-a',
      period: period,
    );
    expect(groups.length, 2);
    expect(groups.map((group) => group.share), [50, 50]);
  });
  test('zero expenses does not divide by zero; grouping stays empty', () {
    expect(calculateCategoryShare(0, 0), 0);
    expect(calculateCategoryShare(100, 0), 0);
    expect(calculateCategoryShare(50, 100), 50);
    expect(
      groupExpensesByCategory(
        transactions: [data.first],
        ownerId: 'user-a',
        period: period,
      ),
      isEmpty,
    );
  });
  test('duplicate transaction ids and reload do not double count', () {
    expect(
      calculateTotalIncome(
        transactions: [...data, ...data],
        ownerId: 'user-a',
        period: period,
      ),
      1500,
    );
    expect(
      calculateTotalExpense(
        transactions: [...data, ...data],
        ownerId: 'user-a',
        period: period,
      ),
      600,
    );
    expect(
      groupExpensesByCategory(
        transactions: [...data, ...data],
        ownerId: 'user-a',
        period: period,
      ).first.amount,
      400,
    );
    expect(
      calculateTotalExpense(
        transactions: data,
        ownerId: 'user-a',
        period: period,
      ),
      600,
    );
  });
  for (final values in [
    (600, 400, MonthComparisonState.increased, 50.0),
    (200, 400, MonthComparisonState.decreased, -50.0),
    (400, 400, MonthComparisonState.unchanged, 0.0),
    (0, 400, MonthComparisonState.decreased, -100.0),
  ]) {
    test('comparison current ${values.$1}, previous ${values.$2}', () {
      final result = calculateMonthComparison(
        currentExpense: values.$1,
        previousExpense: values.$2,
      );
      expect(result.state, values.$3);
      expect(result.difference, values.$1 - values.$2);
      expect(result.percentageChange, values.$4);
    });
  }
  test(
    'previous zero and both zero have separate states and nullable percentage',
    () {
      final empty = calculateMonthComparison(
        currentExpense: 0,
        previousExpense: 0,
      );
      final newExpense = calculateMonthComparison(
        currentExpense: 600,
        previousExpense: 0,
      );
      expect(empty.state, MonthComparisonState.noExpenses);
      expect(empty.percentageChange, isNull);
      expect(newExpense.state, MonthComparisonState.noBaseline);
      expect(newExpense.percentageChange, isNull);
      expect(newExpense.difference, 600);
    },
  );
  test(
    'calculator joins fixed data and independent current/prior calendar periods',
    () {
      final summary = const DashboardCalculator().calculate(
        transactions: data,
        ownerId: 'user-a',
        period: period,
        currentMonth: period,
        previousMonth: DashboardPeriod(
          from: date(1, month: 9),
          to: date(30, month: 9),
        ),
      );
      expect(summary.totalIncome, 1500);
      expect(summary.totalExpense, 600);
      expect(summary.balanceDifference, 900);
      expect(summary.comparison.previousExpense, 400);
      expect(summary.comparison.percentageChange, 50);
    },
  );
  test('month filter, leap February and inclusive range validation', () {
    final leap =
        (dashboardMonthPeriod(2, 2024) as Success<DashboardPeriod>).value;
    expect(leap.from, date(1, month: 2, year: 2024));
    expect(leap.to, date(29, month: 2, year: 2024));
    expect(
      validateDashboardFilter(
        const DashboardFilterInput(
          mode: DashboardFilterMode.range,
          fromDate: '2026-10-08',
          toDate: '2026-10-08',
        ),
        date(8),
      ),
      isA<Success<DashboardPeriod>>(),
    );
    expect(
      (validateDashboardFilter(
                const DashboardFilterInput(
                  mode: DashboardFilterMode.range,
                  fromDate: '2026-10-09',
                  toDate: '2026-10-08',
                ),
                date(8),
              )
              as Failure)
          .code,
      DomainErrorCode.reversedDateRange,
    );
  });
}
