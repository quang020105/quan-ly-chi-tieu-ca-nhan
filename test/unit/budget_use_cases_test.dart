import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/data/budget_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/add_contribution_use_case.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_transaction_processor.dart';
import '../support/fakes.dart';
import '../support/fake_budget_repository.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_repository.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fake_savings_contribution_repository.dart';

BudgetInput input({
  Object? month = 10,
  Object? year = 2026,
  String? scope = 'allExpenses',
  String? category,
  Object? limit = 1000000,
}) => BudgetInput(
  month: month,
  year: year,
  scope: scope,
  categoryId: category,
  limitAmount: limit,
);
void main() {
  late FakeAuthRepository auth;
  late FakeCategoryRepository categories;
  late FakeBudgetRepository repository;
  late FakeTransactionRepository financial;
  late FixedClock clock;
  late SaveBudgetUseCase save;
  late GetBudgetProgressUseCase progress;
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
          id: 'food',
          ownerId: 'user-a',
          name: 'Food',
          type: CategoryType.expense,
        ),
        Category(
          id: 'i',
          ownerId: 'user-a',
          name: 'Salary',
          type: CategoryType.income,
        ),
        Category(
          id: 'other',
          ownerId: 'user-b',
          name: 'Other',
          type: CategoryType.expense,
        ),
      ]);
    repository = FakeBudgetRepository(auth, categories);
    clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    financial = FakeTransactionRepository(auth, categories, clock);
    save = SaveBudgetUseCase(repository, categories, auth);
    progress = GetBudgetProgressUseCase(repository, financial, auth);
  });
  tearDown(() async {
    await auth.changes.close();
    await categories.changes.close();
    await repository.changes.close();
    await financial.changes.close();
  });
  Future<BudgetProgress> tracked() async =>
      (await progress() as Success<List<BudgetProgress>>).value.single;
  TransactionInput transaction({
    String category = 'e',
    int amount = 100,
    String type = 'expense',
    String date = '2026-10-08',
  }) => TransactionInput(
    type: type,
    amount: amount,
    categoryId: category,
    transactionDate: date,
  );
  final invalid = <String, BudgetInput>{
    'month zero': input(month: 0),
    'month 13': input(month: 13),
    'month blank': input(month: ''),
    'year malformed': input(year: 'abc'),
    'scope missing': input(scope: null),
    'scope invalid': input(scope: 'income'),
    'category required': input(scope: 'category'),
    'limit zero': input(limit: 0),
    'limit overflow': input(limit: 1000000001),
    'limit decimal': input(limit: '1.5'),
    'limit blank': input(limit: ''),
  };
  for (final entry in invalid.entries) {
    test('${entry.key} stops before repository/category access', () async {
      expect(await save('b', entry.value), isA<Failure<void>>());
      expect(repository.writes, 0);
      expect(categories.calls, 0);
      expect(repository.records, isEmpty);
    });
  }
  test(
    'category missing, other user, income and unsafe owner cannot save',
    () async {
      for (final category in ['missing', 'other', 'i']) {
        expect(
          await save('b', input(scope: 'category', category: category)),
          isA<Failure<void>>(),
        );
        expect(repository.writes, 0);
      }
      categories.unsafeCategory = const Category(
        id: 'e',
        ownerId: 'user-b',
        name: 'Private',
        type: CategoryType.expense,
      );
      expect(
        (await save('b', input(scope: 'category', category: 'e')) as Failure)
            .code,
        DomainErrorCode.permissionDenied,
      );
      expect(repository.records, isEmpty);
    },
  );
  test(
    'past/current/future budgets and overlapping scopes remain allowed',
    () async {
      for (final year in [2000, 2026, 2099]) {
        expect(await save('$year', input(year: year)), isA<Success<void>>());
      }
      expect(
        await save('category', input(scope: 'category', category: 'e')),
        isA<Success<void>>(),
      );
      expect(await save('another-all', input()), isA<Success<void>>());
      expect(repository.records.length, 5);
    },
  );
  test(
    'CRUD and idempotent create use session; user B cannot read or mutate A budgets',
    () async {
      expect(await save('b', input()), isA<Success<void>>());
      expect(await save('b', input()), isA<Success<void>>());
      expect(repository.writes, 1);
      expect(
        await save('b', input(limit: 2), isUpdate: true),
        isA<Success<void>>(),
      );
      auth.setUser(userB);
      expect(
        (await progress() as Success<List<BudgetProgress>>).value,
        isEmpty,
      );
      expect(
        await save('b', input(limit: 3), isUpdate: true),
        isA<Failure<void>>(),
      );
      expect(
        await DeleteBudgetUseCase(repository, auth)('b'),
        isA<Failure<void>>(),
      );
      expect(repository.records['user-a/b']!.draft.limitAmount, 2);
      auth.setUser(userA);
      expect(
        await DeleteBudgetUseCase(repository, auth)('b'),
        isA<Success<void>>(),
      );
      expect(repository.records, isEmpty);
    },
  );
  test('no login rejects all operations without read/write', () async {
    auth.currentUser = null;
    expect(
      (await save('b', input()) as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect((await progress() as Failure).code, DomainErrorCode.unauthenticated);
    expect(
      (await DeleteBudgetUseCase(repository, auth)('b') as Failure).code,
      DomainErrorCode.unauthenticated,
    );
    expect(repository.reads, 0);
    expect(repository.writes, 0);
  });
  test(
    'save/read failures propagate, never pretend empty or success',
    () async {
      repository.failure = DomainErrorCode.networkFailure;
      expect(
        (await save('b', input()) as Failure).code,
        DomainErrorCode.networkFailure,
      );
      expect(repository.records, isEmpty);
      expect(
        (await progress() as Failure).code,
        DomainErrorCode.networkFailure,
      );
      repository.failure = null;
      await save('b', input());
      financial.failure = DomainErrorCode.networkFailure;
      expect(
        (await progress() as Failure).code,
        DomainErrorCode.networkFailure,
      );
    },
  );
  test(
    'mis-scoped budget and financial adapters are rejected before exposing results',
    () async {
      repository.unsafeList = [
        const Budget(
          id: 'b',
          ownerId: 'user-b',
          draft: BudgetDraft(
            period: BudgetPeriod(month: 10, year: 2026),
            selection: BudgetScopeSelection(scope: BudgetScope.allExpenses),
            limitAmount: 1,
          ),
        ),
      ];
      expect(
        (await progress() as Failure).code,
        DomainErrorCode.permissionDenied,
      );
      expect(financial.reads, 0);
      repository.unsafeList = null;
      await save('b', input());
      financial.unsafeList = [
        FinancialTransaction(
          id: 'private',
          ownerId: 'user-b',
          requestId: 'private',
          draft: TransactionDraft(
            type: TransactionType.expense,
            amount: 1,
            categoryId: 'e',
            note: '',
            transactionDate: clock.today(),
          ),
        ),
      ];
      expect(
        (await progress() as Failure).code,
        DomainErrorCode.permissionDenied,
      );
    },
  );
  test(
    'expense add/edit/delete and scope/date changes are reflected on reload',
    () async {
      await save('b', input(scope: 'category', category: 'e'));
      final create = CreateTransactionUseCase(
        financial,
        categories,
        auth,
        clock,
      );
      final update = UpdateTransactionUseCase(
        financial,
        categories,
        auth,
        clock,
      );
      final delete = DeleteTransactionUseCase(financial, auth);
      await create('t', transaction(amount: 100));
      expect((await tracked()).spent, 100);
      await update('t', transaction(amount: 200));
      expect((await tracked()).spent, 200);
      await update('t', transaction(category: 'food', amount: 200));
      expect((await tracked()).spent, 0);
      await update('t', transaction(date: '2026-09-30'));
      expect((await tracked()).spent, 0);
      await update('t', transaction());
      expect((await tracked()).spent, 100);
      await delete('t');
      expect((await tracked()).spent, 0);
    },
  );
  test(
    'warning is advisory: expense still saves after budget exceeded',
    () async {
      await save('b', input(limit: 1));
      final create = CreateTransactionUseCase(
        financial,
        categories,
        auth,
        clock,
      );
      expect(await create('t1', transaction(amount: 2)), isA<Success<void>>());
      expect((await tracked()).status, BudgetStatus.exceeded);
      expect(await create('t2', transaction(amount: 3)), isA<Success<void>>());
      expect((await tracked()).spent, 5);
      expect((await tracked()).remaining, -4);
    },
  );
  test(
    'savings contribution does not affect budget or financial transactions',
    () async {
      await save('b', input());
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
      final contributions = FakeSavingsContributionRepository(goals);
      final add = AddContributionUseCase(contributions, goals, auth, clock);
      final before = (await tracked()).spent;
      expect(await add(goalId: 'g', amount: 500), isA<Success<void>>());
      expect((await tracked()).spent, before);
      expect(financial.documents, isEmpty);
      expect(goals.contributionDocuments, isNotEmpty);
    },
  );
  test(
    'recurring transaction counted normally once after reload and replay',
    () async {
      await save('b', input());
      final recurring = FakeRecurringRepository(
        auth,
        categories,
        clock,
        financial,
      );
      addTearDown(recurring.changes.close);
      final item = RecurringSchedule(
        id: 's',
        ownerId: 'user-a',
        draft: RecurringDraft(
          frequency: RecurringFrequency.month,
          transaction: TransactionDraft(
            type: TransactionType.expense,
            amount: 500,
            categoryId: 'e',
            transactionDate: clock.today(),
            note: 'Recurring',
          ),
        ),
      );
      recurring.seed(item);
      final processor = RecurringTransactionProcessor(
        recurring,
        recurring,
        categories,
        auth,
        clock,
      );
      expect(
        await processor.processOccurrence(item),
        isA<Success<OccurrenceOutcome>>(),
      );
      expect((await tracked()).spent, 500);
      await processor.processOccurrence(item);
      expect((await tracked()).spent, 500);
      expect((await tracked()).spent, 500);
    },
  );
  test(
    'duplicate snapshot entries count once; source includes income but budget skips it',
    () async {
      await save('b', input());
      final create = CreateTransactionUseCase(
        financial,
        categories,
        auth,
        clock,
      );
      await create('e', transaction(amount: 100));
      await create(
        'i',
        transaction(type: 'income', category: 'i', amount: 500),
      );
      final list =
          (await financial.getAll() as Success<List<FinancialTransaction>>)
              .value;
      financial.unsafeList = [...list, ...list];
      expect((await tracked()).spent, 100);
    },
  );
  test(
    'budget codec round trip and rejects unsupported scope/money/period/owner types',
    () {
      const codec = BudgetCodec();
      final draft =
          (const BudgetFieldsValidator().validate(input())
                  as Success<BudgetDraft>)
              .value;
      final data = codec.document('user-a', draft);
      expect(
        (codec.decode('b', data) as Success<Budget>).value.draft.limitAmount,
        1000000,
      );
      for (final change in <Map<String, dynamic>>[
        {'scope': 'income'},
        {'limitAmount': 0},
        {'limitAmount': 1.0},
        {'month': 0},
        {'year': '2026'},
        {'ownerId': 1},
        {'categoryId': 'e'},
      ]) {
        expect(codec.decode('b', {...data, ...change}), isA<Failure<Budget>>());
      }
    },
  );
}
