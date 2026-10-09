import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/get_dashboard_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/data/csv_report_generator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/export_report_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_filter_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/add_contribution_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/get_goal_progress_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_progress_calculator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/search_transactions_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/validate_transaction_filter_use_case.dart';
import 'fake_budget_repository.dart';
import 'fake_recurring_repository.dart';
import 'fake_report_services.dart';
import 'fake_savings_contribution_repository.dart';
import 'fake_savings_goal_repository.dart';
import 'fake_transaction_repository.dart';
import 'fakes.dart';

T successValue<T>(DomainResult<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

CalendarDate integrationDate(int month, int day) =>
    successValue(CalendarDate.create(2026, month, day));

/// A single financial store is shared by CRUD, recurring, budget, dashboard
/// and export. Savings has its own ledger, just like production repositories.
class BusinessIntegrationFixture {
  BusinessIntegrationFixture() {
    categories = FakeCategoryRepository(auth);
    for (final uid in [userA.id, userB.id]) {
      categories.records.addAll([
        Category(
          id: 'food',
          ownerId: uid,
          name: 'Ăn uống $uid',
          type: CategoryType.expense,
        ),
        Category(
          id: 'travel',
          ownerId: uid,
          name: 'Đi lại $uid',
          type: CategoryType.expense,
        ),
        Category(
          id: 'salary',
          ownerId: uid,
          name: 'Lương $uid',
          type: CategoryType.income,
        ),
      ]);
    }
    financial = FakeTransactionRepository(auth, categories, clock);
    recurring = FakeRecurringRepository(auth, categories, clock, financial);
    budgets = FakeBudgetRepository(auth, categories);
    goals = FakeSavingsGoalRepository(auth);
    contributions = FakeSavingsContributionRepository(goals);
    for (final uid in [userA.id, userB.id]) {
      goals.seed(
        SavingsGoal(
          id: 'goal',
          ownerId: uid,
          name: 'Tiết kiệm $uid',
          targetAmount: 1000,
          savedAmount: 0,
        ),
      );
      for (final month in [9, 10]) {
        for (final category in [null, 'food', 'travel']) {
          budgets.seed(
            Budget(
              id: '$month-${category ?? 'all'}',
              ownerId: uid,
              draft: BudgetDraft(
                period: BudgetPeriod(month: month, year: 2026),
                selection: BudgetScopeSelection(
                  scope: category == null
                      ? BudgetScope.allExpenses
                      : BudgetScope.category,
                  categoryId: category,
                ),
                limitAmount: 1000,
              ),
            ),
          );
        }
      }
    }
  }
  final auth = FakeAuthRepository(userA);
  final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
  late final FakeCategoryRepository categories;
  late final FakeTransactionRepository financial;
  late final FakeRecurringRepository recurring;
  late final FakeBudgetRepository budgets;
  late final FakeSavingsGoalRepository goals;
  late final FakeSavingsContributionRepository contributions;
  final artifacts = FakeReportArtifactRepository();
  final shares = FakeReportFileActions();
  int _reportId = 0;

  CreateTransactionUseCase get create =>
      CreateTransactionUseCase(financial, categories, auth, clock);
  UpdateTransactionUseCase get update =>
      UpdateTransactionUseCase(financial, categories, auth, clock);
  DeleteTransactionUseCase get delete =>
      DeleteTransactionUseCase(financial, auth);
  GetTransactionsUseCase get list => GetTransactionsUseCase(financial, auth);
  SearchTransactionsUseCase get search => SearchTransactionsUseCase(
    financial,
    ValidateTransactionFilterUseCase(categories, auth),
    auth,
  );
  GetBudgetProgressUseCase get budgetProgress =>
      GetBudgetProgressUseCase(budgets, financial, auth);
  GetDashboardUseCase get dashboard =>
      GetDashboardUseCase(financial, auth, clock);
  RecurringTransactionProcessor get processor => RecurringTransactionProcessor(
    recurring,
    recurring,
    categories,
    auth,
    clock,
  );
  AddContributionUseCase get contribute =>
      AddContributionUseCase(contributions, goals, auth, clock);
  GetGoalProgressUseCase get goalProgress => GetGoalProgressUseCase(
    contributions,
    goals,
    auth,
    const SavingsProgressCalculator(),
  );
  ExportReportUseCase get export => ExportReportUseCase(
    financial,
    ReportFilterValidator(categories, auth),
    artifacts,
    {ReportFormat.csv: const CsvReportGenerator()},
    auth,
    () => 'audit-${_reportId++}',
  );

  TransactionInput input({
    int amount = 100,
    String type = 'expense',
    String category = 'food',
    String date = '2026-10-08',
    String note = 'Giao dịch kiểm thử',
  }) => TransactionInput(
    type: type,
    amount: amount,
    categoryId: category,
    transactionDate: date,
    note: note,
  );

  TransactionDraft draft({
    int amount = 100,
    int month = 10,
    int day = 8,
    String category = 'food',
    TransactionType type = TransactionType.expense,
  }) => TransactionDraft(
    type: type,
    amount: amount,
    categoryId: category,
    categoryName: category,
    transactionDate: integrationDate(month, day),
    note: 'Giao dịch kiểm thử',
  );

  RecurringSchedule schedule({
    String id = 'daily',
    int amount = 100,
    int day = 8,
    RecurringStatus status = RecurringStatus.active,
  }) {
    final value = RecurringSchedule(
      id: id,
      ownerId: auth.currentUser!.id,
      status: status,
      draft: RecurringDraft(
        transaction: draft(amount: amount, day: day),
        frequency: RecurringFrequency.day,
      ),
    );
    recurring.seed(value);
    return value;
  }

  Future<List<BudgetProgress>> readBudgets() async =>
      successValue(await budgetProgress());
  Future<DashboardSummary> readDashboard({int month = 10}) async =>
      successValue(
        await dashboard(DashboardFilterInput(month: month, year: 2026)),
      );
  Future<List<List<dynamic>>> csv({
    String from = '2026-10-01',
    String to = '2026-10-31',
    String? category,
    String? type,
  }) async {
    final file = successValue(
      await export(
        ReportInput(
          fromDate: from,
          toDate: to,
          categoryId: category,
          transactionType: type,
          format: 'csv',
        ),
      ),
    );
    return Csv().decode(utf8.decode(file.content.bytes));
  }

  Future<void> close() async {
    await Future.wait([
      auth.changes.close(),
      categories.changes.close(),
      financial.changes.close(),
      recurring.changes.close(),
      budgets.changes.close(),
      goals.changes.close(),
    ]);
  }
}
