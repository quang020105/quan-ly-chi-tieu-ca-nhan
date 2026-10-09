import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_filter.dart';
import '../support/business_integration_fixture.dart';
import '../support/fakes.dart';

void main() {
  late BusinessIntegrationFixture f;
  setUp(() => f = BusinessIntegrationFixture());
  tearDown(() => f.close());

  Future<void> totals(int expense, {int income = 0, int month = 10}) async {
    final dashboard = await f.readDashboard(month: month);
    expect(dashboard.totalExpense, expense);
    expect(dashboard.totalIncome, income);
    expect(dashboard.balanceDifference, income - expense);
    final budgets = await f.readBudgets();
    expect(
      budgets.firstWhere((p) => p.budget.id == '$month-all').spent,
      expense,
    );
  }

  test(
    'FLOW-01 add expense updates observed list, budget, dashboard and complete report',
    () async {
      final events = <List<FinancialTransaction>>[];
      final subscription = f.list.watch().listen(
        (result) => events.add(successValue(result)),
      );
      await Future<void>.delayed(Duration.zero);
      successValue(await f.create('expense-1', f.input(amount: 200)));
      await Future<void>.delayed(Duration.zero);
      expect(events.first, isEmpty);
      expect(events.last.single.id, 'expense-1');
      await totals(200);
      final csv = await f.csv();
      expect(csv.length, 2);
      expect(csv[1][3], '200');
      expect(csv[1].last, 'Giao dịch kiểm thử');
      await subscription.cancel();
    },
  );

  test(
    'FLOW-02 edit amount replaces old amount everywhere without accumulating snapshots',
    () async {
      successValue(await f.create('edit', f.input(amount: 200)));
      await totals(200);
      successValue(await f.update('edit', f.input(amount: 350)));
      await totals(350);
      await totals(350); // Reload does not accumulate.
      expect(successValue(await f.list()).single.draft.amount, 350);
      expect((await f.csv())[1][3], '350');
    },
  );

  test(
    'FLOW-03 edit date/category moves transaction between periods and AND filters once',
    () async {
      successValue(await f.create('move', f.input(amount: 240)));
      successValue(
        await f.update(
          'move',
          f.input(amount: 240, date: '2026-09-30', category: 'travel'),
        ),
      );
      final old = successValue(
        await f.search(
          const TransactionFilterInput(
            fromDate: '2026-10-01',
            toDate: '2026-10-31',
            categoryId: 'food',
          ),
        ),
      );
      final current = successValue(
        await f.search(
          const TransactionFilterInput(
            fromDate: '2026-09-30',
            toDate: '2026-09-30',
            categoryId: 'travel',
            transactionType: 'expense',
          ),
        ),
      );
      expect(old, isEmpty);
      expect(current.single.id, 'move');
      await totals(0);
      await totals(240, month: 9);
      final budgets = await f.readBudgets();
      expect(budgets.firstWhere((p) => p.budget.id == '10-food').spent, 0);
      expect(budgets.firstWhere((p) => p.budget.id == '9-travel').spent, 240);
      expect(
        (await f.readDashboard(month: 9)).categories.single.categoryId,
        'travel',
      );
      expect(await f.csv(category: 'food'), hasLength(1));
      expect(
        await f.csv(
          from: '2026-09-30',
          to: '2026-09-30',
          category: 'travel',
          type: 'expense',
        ),
        hasLength(2),
      );
      expect(successValue(await f.list()), hasLength(1));
    },
  );

  test(
    'FLOW-04 delete removes from all readers; stale create retry never resurrects it',
    () async {
      successValue(await f.create('delete', f.input(amount: 300)));
      successValue(await f.delete('delete'));
      await totals(0);
      expect(successValue(await f.list()), isEmpty);
      expect(await f.csv(), hasLength(1));
      successValue(await f.create('delete', f.input(amount: 300)));
      expect(successValue(await f.list()), isEmpty);
      await totals(0);
      expect(f.financial.receipts, hasLength(1));
    },
  );

  test(
    'FLOW-05 recurring writes the same financial source used by all consumers, at dueDate',
    () async {
      final schedule = f.schedule(amount: 150, day: 7);
      expect(
        successValue(await f.processor.processOccurrence(schedule)),
        OccurrenceOutcome.created,
      );
      final item = successValue(await f.list()).single;
      expect(item.draft.transactionDate, integrationDate(10, 7));
      await totals(150);
      expect((await f.csv())[1][0], '07/10/2026');
      expect((await f.csv())[1][3], '150');
      successValue(
        await f.update(item.id, f.input(amount: 175, category: 'travel')),
      );
      await totals(175);
      successValue(await f.delete(item.id));
      await totals(0);
      expect(await f.csv(), hasLength(1));
    },
  );

  test(
    'FLOW-06 same recurring occurrence twice/concurrently produces one transaction',
    () async {
      final schedule = f.schedule(amount: 120);
      final outcomes = await Future.wait([
        f.processor.processOccurrence(schedule),
        f.processor.processOccurrence(schedule),
      ]);
      expect(
        outcomes.map(successValue),
        containsAll([
          OccurrenceOutcome.created,
          OccurrenceOutcome.alreadyProcessed,
        ]),
      );
      expect(
        successValue(await f.processor.processOccurrence(schedule)),
        OccurrenceOutcome.alreadyProcessed,
      );
      expect(f.recurring.processed, hasLength(1));
      expect(f.financial.receipts, hasLength(1));
      expect(successValue(await f.list()), hasLength(1));
      await totals(120);
      expect(await f.csv(), hasLength(2));
    },
  );

  test(
    'FLOW-07 recurring save failure leaves occurrence/due date/financial store untouched',
    () async {
      final schedule = f.schedule(amount: 130);
      f.recurring.commitFailure = DomainErrorCode.networkFailure;
      expect(
        await f.processor.processOccurrence(schedule),
        isA<Failure<OccurrenceOutcome>>(),
      );
      expect(f.recurring.processed, isEmpty);
      expect(f.financial.documents, isEmpty);
      expect(f.financial.receipts, isEmpty);
      expect(
        successValue(await f.recurring.get(schedule.id)).nextDueDate,
        schedule.nextDueDate,
      );
      await totals(0);
      expect(await f.csv(), hasLength(1));
      f.recurring.commitFailure = null;
      expect(
        successValue(await f.processor.processOccurrence(schedule)),
        OccurrenceOutcome.created,
      );
      await totals(130);
    },
  );

  test(
    'FLOW-07b lost recurring acknowledgement is error; retry cannot add a second occurrence',
    () async {
      final schedule = f.schedule(amount: 140);
      f.recurring.lostAckOnce = true;
      expect(
        await f.processor.processOccurrence(schedule),
        isA<Failure<OccurrenceOutcome>>(),
      );
      expect(
        successValue(await f.processor.processOccurrence(schedule)),
        OccurrenceOutcome.alreadyProcessed,
      );
      await totals(140);
      expect(await f.csv(), hasLength(2));
    },
  );

  test(
    'FLOW-08 contributions increase savings only; repeated reload never doubles money',
    () async {
      successValue(await f.create('expense', f.input(amount: 210)));
      successValue(
        await f.create(
          'income',
          f.input(amount: 600, type: 'income', category: 'salary'),
        ),
      );
      final beforeCsv = await f.csv();
      successValue(await f.contribute(goalId: 'goal', amount: 500));
      for (var reload = 0; reload < 3; reload++) {
        final goal = successValue(await f.goalProgress('goal'));
        expect(goal.savedAmount, 500);
        expect(goal.progressPercent, 50);
        await totals(210, income: 600);
        expect(await f.csv(), beforeCsv);
      }
      expect(f.financial.documents, hasLength(2));
      final ledger = f.goals.contributionDocuments['user-a/goal']!;
      expect(ledger['entries'], hasLength(1));
      successValue(await DeleteSavingsGoalUseCase(f.goals, f.auth)('goal'));
      expect(f.goals.contributionDocuments, isEmpty);
      expect(f.goals.documents.containsKey('user-a/goal'), isFalse);
      await totals(210, income: 600);
    },
  );

  test(
    'FLOW-09 session switch scopes every domain reader and rejects old ownership',
    () async {
      successValue(await f.create('same-id', f.input(amount: 220)));
      f.auth.setUser(userB);
      successValue(await f.create('same-id', f.input(amount: 330)));
      expect(successValue(await f.list()).single.ownerId, userB.id);
      await totals(330);
      expect((await f.csv())[1][3], '330');
      f.auth.setUser(userA);
      expect(successValue(await f.list()).single.ownerId, userA.id);
      await totals(220);
      expect((await f.csv())[1][3], '220');
    },
  );

  test(
    'FLOW-11 failed CRUD/contribution/export persists no partial state and returns failure',
    () async {
      f.financial.failure = DomainErrorCode.permissionDenied;
      expect(await f.create('failed', f.input()), isA<Failure<void>>());
      expect(f.financial.documents, isEmpty);
      expect(f.financial.receipts, isEmpty);
      expect(await f.budgetProgress(), isA<Failure<List<BudgetProgress>>>());
      expect(await f.dashboard(constDashboard), isA<Failure>());
      expect(await f.export(reportInput), isA<Failure<ReportArtifact>>());
      expect(f.artifacts.artifacts, isEmpty);
      f.financial.failure = null;
      successValue(await f.create('valid', f.input(amount: 250)));
      f.financial.failure = DomainErrorCode.networkFailure;
      expect(
        await f.update('valid', f.input(amount: 400)),
        isA<Failure<void>>(),
      );
      expect(await f.delete('valid'), isA<Failure<void>>());
      f.financial.failure = null;
      await totals(250);
      f.contributions.failure = DomainErrorCode.networkFailure;
      expect(
        await f.contribute(goalId: 'goal', amount: 500),
        isA<Failure<void>>(),
      );
      expect(await f.goalProgress('goal'), isA<Failure>());
      f.contributions.failure = null;
      expect(successValue(await f.goalProgress('goal')).savedAmount, 0);
      expect(f.goals.contributionDocuments, isEmpty);
      f.artifacts.failure = DomainErrorCode.reportCreateFailure;
      expect(await f.export(reportInput), isA<Failure<ReportArtifact>>());
      expect(f.artifacts.artifacts, isEmpty);
    },
  );

  test(
    'FLOW-12 repeated create and lost acknowledgement use one receipt; stale retry never overwrites edit',
    () async {
      f.financial.failAfterCommitOnce = true;
      expect(
        await f.create('retry', f.input(amount: 260)),
        isA<Failure<void>>(),
      );
      final retry = await Future.wait([
        f.create('retry', f.input(amount: 260)),
        f.create('retry', f.input(amount: 260)),
      ]);
      retry.forEach(successValue);
      expect(f.financial.documents, hasLength(1));
      expect(f.financial.receipts, hasLength(1));
      successValue(await f.update('retry', f.input(amount: 270)));
      successValue(await f.create('retry', f.input(amount: 260)));
      await totals(270);
      expect((await f.csv())[1][3], '270');
    },
  );

  test(
    'FLOW-12b category and goal retries keep stable IDs after lost acknowledgement',
    () async {
      final category = CreateCategoryUseCase(f.categories, f.auth);
      f.categories.failAfterCommitOnce = true;
      expect(
        await category('Mua sắm', 'expense', requestId: 'category-save'),
        isA<Failure<void>>(),
      );
      successValue(
        await category('Mua sắm', 'expense', requestId: 'category-save'),
      );
      expect(
        f.categories.owned.where((c) => c.id == 'category-save'),
        hasLength(1),
      );
      expect(
        (await category('Tên khác', 'expense', requestId: 'category-save')
                as Failure)
            .code,
        DomainErrorCode.idempotencyConflict,
      );
      final createGoal = CreateSavingsGoalUseCase(f.goals, f.auth);
      f.goals.failAfterCommitOnce = true;
      expect(
        await createGoal(
          name: 'Máy tính',
          targetAmount: 1000,
          requestId: 'goal-save',
        ),
        isA<Failure<void>>(),
      );
      successValue(
        await createGoal(
          name: 'Máy tính',
          targetAmount: 1000,
          requestId: 'goal-save',
        ),
      );
      successValue(
        await f.contribute(
          goalId: 'goal-save',
          amount: 500,
          requestId: 'contribution-save',
        ),
      );
      successValue(
        await createGoal(
          name: 'Máy tính',
          targetAmount: 1000,
          requestId: 'goal-save',
        ),
      );
      expect(successValue(await f.goals.get('goal-save')).savedAmount, 500);
      expect(
        (await createGoal(
                  name: 'Máy tính',
                  targetAmount: 2000,
                  requestId: 'goal-save',
                )
                as Failure)
            .code,
        DomainErrorCode.idempotencyConflict,
      );
      await totals(0);
    },
  );

  test(
    'FLOW-12c contribution lost acknowledgement/repeated save increases progress once',
    () async {
      f.contributions.failAfterCommitOnce = true;
      expect(
        await f.contribute(goalId: 'goal', amount: 500, requestId: 'once'),
        isA<Failure<void>>(),
      );
      final retries = await Future.wait([
        f.contribute(goalId: 'goal', amount: 500, requestId: 'once'),
        f.contribute(goalId: 'goal', amount: 500, requestId: 'once'),
      ]);
      retries.forEach(successValue);
      final progress = successValue(await f.goalProgress('goal'));
      expect(progress.savedAmount, 500);
      expect(progress.progressPercent, 50);
      expect(progress.contributions, hasLength(1));
      expect(
        (await f.contribute(goalId: 'goal', amount: 400, requestId: 'once')
                as Failure)
            .code,
        DomainErrorCode.idempotencyConflict,
      );
      await totals(0);
      expect(await f.csv(), hasLength(1));
      // An intentional new action with another key remains allowed.
      successValue(
        await f.contribute(goalId: 'goal', amount: 500, requestId: 'next'),
      );
      expect(successValue(await f.goalProgress('goal')).savedAmount, 1000);
    },
  );
}

const constDashboard = DashboardFilterInput(month: 10, year: 2026);
const reportInput = ReportInput(
  fromDate: '2026-10-01',
  toDate: '2026-10-31',
  format: 'csv',
);
