import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_lifecycle_adapter.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transactions_page.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_repository.dart';

void main() {
  testWidgets(
    'processor invoked after login, app resume and transaction refresh',
    (tester) async {
      final auth = FakeAuthRepository();
      final categories = FakeCategoryRepository(auth);
      final clock = FixedClock(DateTime.utc(2026, 10, 8));
      final financial = FakeTransactionRepository(auth, categories, clock);
      var calls = 0;
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          categoryRepositoryProvider.overrideWithValue(categories),
          transactionRepositoryProvider.overrideWithValue(financial),
          recurringRunProvider.overrideWithValue(() async {
            calls++;
            return const Success(
              RecurringProcessingReport(createdCount: 0, issues: []),
            );
          }),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await auth.changes.close();
        await categories.changes.close();
        await financial.changes.close();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const RecurringLifecycleAdapter(
            child: MaterialApp(home: Scaffold(body: TransactionsPage())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      auth.setUser(userA);
      await tester.pumpAndSettle();
      expect(calls, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, 2);
      await tester.tap(find.byTooltip('Làm mới giao dịch'));
      await tester.pumpAndSettle();
      expect(calls, 3);
    },
  );
  test('simultaneous app triggers share one run and propagate error', () async {
    final auth = FakeAuthRepository(userA);
    var calls = 0;
    final pending = Completer<DomainResult<RecurringProcessingReport>>();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        recurringRunProvider.overrideWithValue(() {
          calls++;
          return pending.future;
        }),
      ],
    );
    final subscription = container.listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    final controller = container.read(
      recurringProcessingControllerProvider.notifier,
    );
    final first = controller.run(), second = controller.run();
    expect(identical(first, second), isTrue);
    expect(calls, 1);
    pending.complete(const Failure(DomainErrorCode.networkFailure));
    await first;
    expect(
      container.read(recurringProcessingControllerProvider).error,
      DomainErrorCode.networkFailure,
    );
    subscription.close();
    container.dispose();
    await auth.changes.close();
  });
  testWidgets('schedule form CRUD, pause/resume and next due date', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth)
      ..records.add(
        const Category(
          id: 'e',
          ownerId: 'user-a',
          name: 'Điện',
          type: CategoryType.expense,
        ),
      );
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    final financial = FakeTransactionRepository(auth, categories, clock);
    final recurring = FakeRecurringRepository(
      auth,
      categories,
      clock,
      financial,
    );
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        transactionClockProvider.overrideWithValue(clock),
        transactionRepositoryProvider.overrideWithValue(financial),
        recurringScheduleRepositoryProvider.overrideWithValue(recurring),
        recurringOccurrenceRepositoryProvider.overrideWithValue(recurring),
        transactionRequestIdProvider.overrideWithValue(() => 'schedule-1'),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await categories.changes.close();
      await financial.changes.close();
      await recurring.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/recurring');
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch định kỳ.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('recurring-add')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('recurring-save')));
    await tester.tap(find.byKey(const Key('recurring-save')));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng chọn Thu hoặc Chi.'), findsWidgets);
    expect(recurring.records, isEmpty);
    await tester.ensureVisible(find.byKey(const Key('recurring-type')));
    await tester.tap(find.byKey(const Key('recurring-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chi').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('recurring-amount')), '1');
    await tester.ensureVisible(
      find.byType(DropdownButtonFormField<String>).at(1),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Điện').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('recurring-due')),
      '2026-10-09',
    );
    recurring.failure = DomainErrorCode.networkFailure;
    await tester.ensureVisible(find.byKey(const Key('recurring-save')));
    await tester.tap(find.byKey(const Key('recurring-save')));
    await tester.pumpAndSettle();
    expect(recurring.records, isEmpty);
    expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsWidgets);
    recurring.failure = null;
    await tester.ensureVisible(find.byKey(const Key('recurring-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('recurring-save')));
    await tester.pumpAndSettle();
    expect(recurring.records.length, 1);
    expect(find.text('Đến hạn tiếp theo: 09/10/2026'), findsOneWidget);
    await tester.tap(find.text('Tạm dừng'));
    await tester.pumpAndSettle();
    expect(recurring.records.values.single.status, RecurringStatus.paused);
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(recurring.records.values.single.status, RecurringStatus.active);
    await tester.tap(find.byTooltip('Sửa lịch'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('recurring-amount')), '100');
    await tester.ensureVisible(find.byKey(const Key('recurring-save')));
    await tester.tap(find.byKey(const Key('recurring-save')));
    await tester.pumpAndSettle();
    expect(recurring.records.values.single.draft.transaction.amount, 100);
    await tester.tap(find.byTooltip('Xóa lịch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(recurring.records, isEmpty);
    expect(financial.documents, isEmpty);
  });
}
