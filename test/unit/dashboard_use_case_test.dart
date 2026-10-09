import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/get_dashboard_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/add_contribution_use_case.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_repository.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fake_savings_contribution_repository.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeTransactionRepository repository;
  late FixedClock clock;
  late GetDashboardUseCase get;
  setUp(() {
    auth = FakeAuthRepository(userA);
    categories = FakeCategoryRepository(auth)
      ..records.addAll(const [
        Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
        Category(
          id: 'i',
          ownerId: 'user-a',
          name: 'Salary',
          type: CategoryType.income,
        ),
      ]);
    clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    repository = FakeTransactionRepository(auth, categories, clock);
    get = GetDashboardUseCase(repository, auth, clock);
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await repository.changes.close();
  });
  Future<DashboardSummary> summary() async =>
      (await get(const DashboardFilterInput()) as Success<DashboardSummary>)
          .value;
  test(
    'default period uses Vietnam day at UTC month boundary and January previous year',
    () async {
      final vietnam = FixedClock(DateTime.utc(2025, 12, 31, 17));
      final value =
          (await GetDashboardUseCase(repository, auth, vietnam)(
                    const DashboardFilterInput(),
                  )
                  as Success<DashboardSummary>)
              .value;
      expect(value.period.from.year, 2026);
      expect(value.period.from.month, 1);
      expect(value.period.to.day, 31);
      expect(value.comparisonPreviousPeriod.from.year, 2025);
      expect(value.comparisonPreviousPeriod.from.month, 12);
    },
  );
  final invalid = <String, DashboardFilterInput>{
    'month zero': const DashboardFilterInput(month: 0),
    'month 13': const DashboardFilterInput(month: 13),
    'year malformed': const DashboardFilterInput(year: 'bad'),
    'invalid day': const DashboardFilterInput(
      mode: DashboardFilterMode.range,
      fromDate: '2026-02-30',
      toDate: '2026-10-08',
    ),
    'missing endpoints': const DashboardFilterInput(
      mode: DashboardFilterMode.range,
    ),
    'reversed': const DashboardFilterInput(
      mode: DashboardFilterMode.range,
      fromDate: '2026-10-09',
      toDate: '2026-10-08',
    ),
  };
  for (final entry in invalid.entries) {
    test('${entry.key} rejects before transaction query', () async {
      expect(await get(entry.value), isA<Failure<DashboardSummary>>());
      expect(repository.reads, 0);
    });
  }
  test(
    'no login and repository load failure are failures, not zero summaries',
    () async {
      repository.failure = DomainErrorCode.networkFailure;
      expect(
        (await get(const DashboardFilterInput()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      auth.currentUser = null;
      final reads = repository.reads;
      expect(
        (await get(const DashboardFilterInput()) as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      expect(repository.reads, reads);
    },
  );
  test(
    'add/edit/delete read fresh transactionDate and never cached sums',
    () async {
      final create = CreateTransactionUseCase(
        repository,
        categories,
        auth,
        clock,
      );
      final update = UpdateTransactionUseCase(
        repository,
        categories,
        auth,
        clock,
      );
      await create(
        't',
        const TransactionInput(
          type: 'expense',
          amount: 100,
          categoryId: 'e',
          transactionDate: '2026-10-08',
        ),
      );
      repository.documents['user-a/t']!['createdAt'] = DateTime.utc(2000, 1, 1);
      expect((await summary()).totalExpense, 100);
      await update(
        't',
        const TransactionInput(
          type: 'expense',
          amount: 300,
          categoryId: 'e',
          transactionDate: '2026-10-08',
        ),
      );
      expect((await summary()).totalExpense, 300);
      await update(
        't',
        const TransactionInput(
          type: 'expense',
          amount: 300,
          categoryId: 'e',
          transactionDate: '2026-09-30',
        ),
      );
      expect((await summary()).totalExpense, 0);
      expect((await summary()).comparison.previousExpense, 300);
      await DeleteTransactionUseCase(repository, auth)('t');
      expect((await summary()).comparison.previousExpense, 0);
    },
  );
  test(
    'user switch returns new user data and rejects mis-scoped adapter',
    () async {
      final draft = TransactionDraft(
        type: TransactionType.expense,
        amount: 100,
        categoryId: 'e',
        transactionDate: clock.today(),
        note: '',
      );
      repository.seed('user-a', 'a', draft);
      repository.seed(
        'user-b',
        'b',
        TransactionDraft(
          type: TransactionType.expense,
          amount: 200,
          categoryId: 'e',
          transactionDate: clock.today(),
          note: '',
        ),
      );
      expect((await summary()).totalExpense, 100);
      auth.setUser(userB);
      expect((await summary()).totalExpense, 200);
      repository.unsafeList = [
        FinancialTransaction(
          id: 'a',
          ownerId: 'user-a',
          requestId: 'a',
          draft: draft,
        ),
      ];
      expect(
        (await get(const DashboardFilterInput()) as Failure).code,
        DomainErrorCode.permissionDenied,
      );
    },
  );
  test(
    'schedule is excluded until a real transaction exists; replay remains once',
    () async {
      final recurring = FakeRecurringRepository(
        auth,
        categories,
        clock,
        repository,
      );
      addTearDown(recurring.changes.close);
      final schedule = RecurringSchedule(
        id: 's',
        ownerId: 'user-a',
        draft: RecurringDraft(
          frequency: RecurringFrequency.month,
          transaction: TransactionDraft(
            type: TransactionType.expense,
            amount: 100,
            categoryId: 'e',
            transactionDate: clock.today(),
            note: 'Recurring',
          ),
        ),
      );
      recurring.seed(schedule);
      expect((await summary()).totalExpense, 0);
      final processor = RecurringTransactionProcessor(
        recurring,
        recurring,
        categories,
        auth,
        clock,
      );
      await processor.processOccurrence(schedule);
      expect((await summary()).totalExpense, 100);
      await processor.processOccurrence(schedule);
      expect((await summary()).totalExpense, 100);
    },
  );
  test('savings contribution is excluded from both financial totals', () async {
    final goals = FakeSavingsGoalRepository(auth)
      ..seed(
        const SavingsGoal(
          id: 'g',
          ownerId: 'user-a',
          name: 'Goal',
          targetAmount: 1000,
          savedAmount: 0,
        ),
      );
    addTearDown(goals.changes.close);
    final ledger = FakeSavingsContributionRepository(goals);
    expect(
      await AddContributionUseCase(ledger, goals, auth, clock)(
        goalId: 'g',
        amount: 500,
      ),
      isA<Success<void>>(),
    );
    final value = await summary();
    expect(value.totalIncome, 0);
    expect(value.totalExpense, 0);
    expect(value.balanceDifference, 0);
    expect(goals.contributionDocuments, isNotEmpty);
  });
}
