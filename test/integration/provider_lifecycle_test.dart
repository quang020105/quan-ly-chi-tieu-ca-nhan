import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/auth/domain/auth_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/presentation/budget_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/presentation/category_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/presentation/dashboard_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_filter.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_search_providers.dart';
import '../support/business_integration_fixture.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fakes.dart';
import 'business_flows_test.dart' show reportInput;

const dashboardFilter = DashboardFilterInput(month: 10, year: 2026);
const searchFilter = TransactionFilterInput();

void main() {
  late BusinessIntegrationFixture f;
  late ProviderContainer container;
  setUp(() async {
    f = BusinessIntegrationFixture();
    container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(f.auth),
        categoryRepositoryProvider.overrideWithValue(f.categories),
        transactionRepositoryProvider.overrideWithValue(f.financial),
        transactionClockProvider.overrideWithValue(f.clock),
        savingsClockProvider.overrideWithValue(f.clock),
        savingsGoalRepositoryProvider.overrideWithValue(f.goals),
        savingsContributionRepositoryProvider.overrideWithValue(
          f.contributions,
        ),
        budgetRepositoryProvider.overrideWithValue(f.budgets),
        recurringScheduleRepositoryProvider.overrideWithValue(f.recurring),
        recurringOccurrenceRepositoryProvider.overrideWithValue(f.recurring),
        reportArtifactRepositoryProvider.overrideWithValue(f.artifacts),
        reportFileActionsProvider.overrideWithValue(f.shares),
      ],
    );
    container.listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
  });
  tearDown(() async {
    container.dispose();
    await f.close();
  });

  Future<void> settle() async {
    for (var pass = 0; pass < 5; pass++) {
      await Future<void>.delayed(Duration.zero);
      await container.pump();
    }
  }

  void observeUserData() {
    container.listen(categoriesProvider, (_, _) {});
    container.listen(transactionsProvider, (_, _) {});
    container.listen(transactionProvider('private'), (_, _) {});
    container.listen(transactionSearchProvider(searchFilter), (_, _) {});
    container.listen(financialTransactionsSnapshotProvider, (_, _) {});
    container.listen(budgetsProvider, (_, _) {});
    container.listen(budgetProgressProvider, (_, _) {});
    container.listen(dashboardProvider(dashboardFilter), (_, _) {});
    container.listen(savingsGoalsProvider, (_, _) {});
    container.listen(savingsGoalProvider('goal'), (_, _) {});
    container.listen(goalContributionsProvider('goal'), (_, _) {});
    container.listen(goalProgressProvider('goal'), (_, _) {});
    container.listen(recurringSchedulesProvider, (_, _) {});
    container.listen(reportControllerProvider, (_, _) {});
    container.listen(categoryControllerProvider, (_, _) {});
  }

  test(
    'FLOW-01 provider wiring: controller create/edit/delete invalidates search, budget and dashboard',
    () async {
      observeUserData();
      await settle();
      container.listen(
        transactionEditorControllerProvider('private'),
        (_, _) {},
      );
      final editor = container.read(
        transactionEditorControllerProvider('private').notifier,
      );
      for (final amount in [100, 175]) {
        if (amount == 100) {
          successValue(await editor.create(f.input(amount: amount)));
        } else {
          successValue(await editor.update('private', f.input(amount: amount)));
        }
        await settle();
        expect(
          successValue(
            await container.read(
              transactionSearchProvider(searchFilter).future,
            ),
          ).single.draft.amount,
          amount,
        );
        expect(
          successValue(
            container.read(transactionsProvider).asData!.value,
          ).single.draft.amount,
          amount,
        );
        expect(
          successValue(
            container.read(budgetProgressProvider).asData!.value,
          ).firstWhere((p) => p.budget.id == '10-all').spent,
          amount,
        );
        expect(
          successValue(
            await container.read(dashboardProvider(dashboardFilter).future),
          ).totalExpense,
          amount,
        );
      }
      container.listen(transactionDeleteControllerProvider, (_, _) {});
      successValue(
        await container
            .read(transactionDeleteControllerProvider.notifier)
            .delete('private'),
      );
      await settle();
      expect(
        successValue(
          await container.read(transactionSearchProvider(searchFilter).future),
        ),
        isEmpty,
      );
      expect(
        successValue(
          await container.read(dashboardProvider(dashboardFilter).future),
        ).totalExpense,
        0,
      );
      expect(
        successValue(
          container.read(budgetProgressProvider).asData!.value,
        ).firstWhere((p) => p.budget.id == '10-all').spent,
        0,
      );
    },
  );

  test(
    'FLOW-05 processor controller refreshes all financial providers after occurrence',
    () async {
      f.schedule(amount: 185);
      observeUserData();
      await settle();
      successValue(
        await container
            .read(recurringProcessingControllerProvider.notifier)
            .run(),
      );
      await settle();
      expect(
        successValue(
          await container.read(transactionSearchProvider(searchFilter).future),
        ),
        hasLength(1),
      );
      expect(
        successValue(
          await container.read(dashboardProvider(dashboardFilter).future),
        ).totalExpense,
        185,
      );
      expect(
        successValue(
          container.read(budgetProgressProvider).asData!.value,
        ).firstWhere((p) => p.budget.id == '10-all').spent,
        185,
      );
    },
  );

  test(
    'FLOW-09 all subscribed providers replace account data, including same document IDs',
    () async {
      successValue(await f.create('private', f.input(amount: 123)));
      successValue(await f.contribute(goalId: 'goal', amount: 500));
      f.schedule();
      observeUserData();
      await settle();
      successValue(
        await container
            .read(reportControllerProvider.notifier)
            .export(reportInput),
      );
      expect(
        container.read(reportControllerProvider).artifact?.ownerId,
        userA.id,
      );
      f.auth.setUser(userB);
      successValue(await f.create('private', f.input(amount: 456)));
      f.schedule();
      await settle();
      expect(
        successValue(
          container.read(categoriesProvider).asData!.value,
        ).map((c) => c.ownerId).toSet(),
        {userB.id},
      );
      expect(
        successValue(
          container.read(transactionsProvider).asData!.value,
        ).single.ownerId,
        userB.id,
      );
      expect(
        successValue(
          container.read(transactionProvider('private')).asData!.value,
        ).draft.amount,
        456,
      );
      expect(
        successValue(
          await container.read(transactionSearchProvider(searchFilter).future),
        ).single.ownerId,
        userB.id,
      );
      expect(
        successValue(
          await container.read(financialTransactionsSnapshotProvider.future),
        ).single.ownerId,
        userB.id,
      );
      expect(
        successValue(
          container.read(budgetsProvider).asData!.value,
        ).map((b) => b.ownerId).toSet(),
        {userB.id},
      );
      expect(
        successValue(
          container.read(budgetProgressProvider).asData!.value,
        ).firstWhere((p) => p.budget.id == '10-all').spent,
        456,
      );
      expect(
        successValue(
          await container.read(dashboardProvider(dashboardFilter).future),
        ).totalExpense,
        456,
      );
      expect(
        successValue(
          container.read(savingsGoalsProvider).asData!.value,
        ).single.ownerId,
        userB.id,
      );
      expect(
        successValue(
          container.read(savingsGoalProvider('goal')).asData!.value,
        ).ownerId,
        userB.id,
      );
      expect(
        successValue(
          container.read(goalContributionsProvider('goal')).asData!.value,
        ),
        isEmpty,
      );
      expect(
        successValue(
          container.read(goalProgressProvider('goal')).asData!.value,
        ).savedAmount,
        0,
      );
      expect(
        successValue(
          container.read(recurringSchedulesProvider).asData!.value,
        ).single.ownerId,
        userB.id,
      );
      expect(container.read(reportControllerProvider).artifact, isNull);
      expect(f.artifacts.artifacts, isEmpty);
    },
  );

  test(
    'FLOW-10 logout resets every user data provider and report file even while subscribed',
    () async {
      successValue(await f.create('private', f.input()));
      successValue(await f.contribute(goalId: 'goal', amount: 250));
      f.schedule();
      observeUserData();
      await settle();
      successValue(
        await container
            .read(reportControllerProvider.notifier)
            .export(reportInput),
      );
      successValue(await SignOutUseCase(f.auth)());
      await settle();
      final results = [
        container.read(categoriesProvider).asData!.value,
        container.read(transactionsProvider).asData!.value,
        container.read(transactionProvider('private')).asData!.value,
        await container.read(transactionSearchProvider(searchFilter).future),
        await container.read(financialTransactionsSnapshotProvider.future),
        container.read(budgetsProvider).asData!.value,
        container.read(budgetProgressProvider).asData!.value,
        await container.read(dashboardProvider(dashboardFilter).future),
        container.read(savingsGoalsProvider).asData!.value,
        container.read(savingsGoalProvider('goal')).asData!.value,
        container.read(goalContributionsProvider('goal')).asData!.value,
        container.read(goalProgressProvider('goal')).asData!.value,
        container.read(recurringSchedulesProvider).asData!.value,
      ];
      for (final result in results) {
        expect(result, isA<Failure>());
        expect((result as Failure).code, DomainErrorCode.unauthenticated);
      }
      expect(container.read(reportControllerProvider).artifact, isNull);
      expect(container.read(reportControllerProvider).error, isNull);
      expect(f.artifacts.artifacts, isEmpty);
    },
  );

  test(
    'FLOW-11 load failure reaches every dependent error state; successful retry restores data',
    () async {
      successValue(await f.create('private', f.input(amount: 275)));
      observeUserData();
      await settle();
      f.financial.failure = DomainErrorCode.networkFailure;
      f.financial.notify();
      container.read(financialDataRevisionProvider.notifier).changed();
      await settle();
      final failures = [
        container.read(transactionsProvider).asData!.value,
        container.read(transactionProvider('private')).asData!.value,
        await container.read(transactionSearchProvider(searchFilter).future),
        await container.read(financialTransactionsSnapshotProvider.future),
        container.read(budgetProgressProvider).asData!.value,
        await container.read(dashboardProvider(dashboardFilter).future),
      ];
      for (final result in failures) {
        expect((result as Failure).code, DomainErrorCode.networkFailure);
      }
      expect(
        await container
            .read(reportControllerProvider.notifier)
            .export(reportInput),
        isA<Failure<ReportArtifact>>(),
      );
      expect(container.read(reportControllerProvider).artifact, isNull);
      expect(
        container.read(reportControllerProvider).error,
        DomainErrorCode.networkFailure,
      );
      f.financial.failure = null;
      f.financial.notify();
      container.read(financialDataRevisionProvider.notifier).changed();
      await settle();
      expect(
        successValue(
          await container.read(dashboardProvider(dashboardFilter).future),
        ).totalExpense,
        275,
      );
      successValue(
        await container
            .read(reportControllerProvider.notifier)
            .export(reportInput),
      );
      expect(container.read(reportControllerProvider).error, isNull);
    },
  );

  test(
    'FLOW-10 operation state clears on account change and late failure cannot repopulate it',
    () async {
      container.listen(
        transactionEditorControllerProvider('pending'),
        (_, _) {},
      );
      final editor = container.read(
        transactionEditorControllerProvider('pending').notifier,
      );
      f.financial.failure = DomainErrorCode.networkFailure;
      expect(await editor.create(f.input()), isA<Failure<void>>());
      expect(
        container.read(transactionEditorControllerProvider('pending')).error,
        DomainErrorCode.networkFailure,
      );
      f.auth.setUser(userB);
      await settle();
      expect(
        container.read(transactionEditorControllerProvider('pending')).error,
        isNull,
      );
      f.financial.failure = null;
      final pending = Completer<DomainResult<void>>();
      f.financial.pending = pending.future;
      final call = editor.create(f.input());
      await settle();
      f.auth.setUser(null);
      await settle();
      expect(
        container
            .read(transactionEditorControllerProvider('pending'))
            .isRunning,
        isFalse,
      );
      pending.complete(const Failure(DomainErrorCode.networkFailure));
      await call;
      await settle();
      expect(
        container.read(transactionEditorControllerProvider('pending')).error,
        isNull,
      );
      expect(f.financial.documents, isEmpty);
    },
  );

  test(
    'FLOW-12 pending Save button/controller rejects second submit and receipt protects retry',
    () async {
      container.listen(transactionEditorControllerProvider('once'), (_, _) {});
      final editor = container.read(
        transactionEditorControllerProvider('once').notifier,
      );
      final pending = Completer<DomainResult<void>>();
      f.financial.pending = pending.future;
      final first = editor.create(f.input(amount: 290));
      expect(
        (await editor.create(f.input(amount: 290)) as Failure).code,
        DomainErrorCode.operationInProgress,
      );
      pending.complete(const Success(null));
      successValue(await first);
      f.financial.pending = null;
      successValue(await editor.create(f.input(amount: 290)));
      expect(f.financial.documents, hasLength(1));
      expect(f.financial.receipts, hasLength(1));
    },
  );

  test(
    'FLOW-09 pending snapshot from old account never replaces new dashboard/search',
    () async {
      final delayed = DelayedTransactionRepository(f);
      delayed.seed(userA.id, 'old', f.draft(amount: 310));
      delayed.seed(userB.id, 'new', f.draft(amount: 410));
      final isolated = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(f.auth),
          categoryRepositoryProvider.overrideWithValue(f.categories),
          transactionClockProvider.overrideWithValue(f.clock),
          transactionRepositoryProvider.overrideWithValue(delayed),
        ],
      );
      addTearDown(() async {
        isolated.dispose();
        await delayed.changes.close();
      });
      isolated.listen(dashboardProvider(dashboardFilter), (_, _) {});
      isolated.listen(transactionSearchProvider(searchFilter), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      f.auth.setUser(userB);
      await settle();
      final newDashboard = successValue(
        await isolated.read(dashboardProvider(dashboardFilter).future),
      );
      expect(newDashboard.totalExpense, 410);
      expect(
        successValue(
          await isolated.read(transactionSearchProvider(searchFilter).future),
        ).single.ownerId,
        userB.id,
      );
      delayed.oldUserBarrier.complete();
      await settle();
      expect(
        successValue(
          await isolated.read(dashboardProvider(dashboardFilter).future),
        ).totalExpense,
        410,
      );
      expect(
        successValue(
          await isolated.read(transactionSearchProvider(searchFilter).future),
        ).single.ownerId,
        userB.id,
      );
    },
  );
}

class DelayedTransactionRepository extends FakeTransactionRepository {
  DelayedTransactionRepository(BusinessIntegrationFixture f)
    : super(f.auth, f.categories, f.clock);
  final oldUserBarrier = Completer<void>();
  @override
  Future<DomainResult<List<FinancialTransaction>>> getAll() async {
    final uid = session.currentUser?.id;
    final snapshot = await super.getAll();
    if (uid == userA.id) await oldUserBarrier.future;
    return snapshot;
  }
}
