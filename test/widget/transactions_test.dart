import '../support/fake_recurring_runner.dart';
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
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_form.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fakes.dart';

const income = Category(
  id: 'i',
  ownerId: 'user-a',
  name: 'Salary',
  type: CategoryType.income,
);
const expense = Category(
  id: 'e',
  ownerId: 'user-a',
  name: 'Food',
  type: CategoryType.expense,
);

void main() {
  testWidgets('form validates required fields, future date and note 255/256', (
    tester,
  ) async {
    var submits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionForm(
              categories: const [income, expense],
              clock: FixedClock(DateTime.utc(2026, 10, 8, 2)),
              onSubmit: (_) => submits++,
              onCancel: () {},
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(const Key('transaction-date')), '');
    await tester.ensureVisible(find.byKey(const Key('transaction-save')));
    await tester.tap(find.byKey(const Key('transaction-save')));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng chọn Thu hoặc Chi.'), findsOneWidget);
    expect(find.text('Vui lòng nhập số tiền giao dịch.'), findsOneWidget);
    expect(find.text('Vui lòng chọn danh mục.'), findsOneWidget);
    expect(find.text('Vui lòng nhập ngày giao dịch.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('transaction-type')));
    await tester.tap(find.byKey(const Key('transaction-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thu').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('transaction-amount')), '1');
    await tester.ensureVisible(
      find.byType(DropdownButtonFormField<String>).at(1),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salary').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('transaction-date')),
      '2026-10-09',
    );
    await tester.enterText(
      find.byKey(const Key('transaction-note')),
      List.filled(256, 'a').join(),
    );
    await tester.ensureVisible(find.byKey(const Key('transaction-save')));
    await tester.tap(find.byKey(const Key('transaction-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('Ngày giao dịch không được sau hôm nay theo giờ Việt Nam.'),
      findsOneWidget,
    );
    expect(find.text('Ghi chú tối đa 255 ký tự.'), findsOneWidget);
    expect(submits, 0);
    await tester.enterText(
      find.byKey(const Key('transaction-date')),
      '2026-10-08',
    );
    await tester.enterText(
      find.byKey(const Key('transaction-note')),
      List.filled(255, 'a').join(),
    );
    await tester.ensureVisible(find.byKey(const Key('transaction-save')));
    await tester.tap(find.byKey(const Key('transaction-save')));
    await tester.pumpAndSettle();
    expect(submits, 1);
  });

  Future<
    ({
      ProviderContainer container,
      FakeAuthRepository auth,
      FakeCategoryRepository categories,
      FakeTransactionRepository repository,
    })
  >
  setup(WidgetTester tester) async {
    final auth = FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth)
      ..records.addAll([income, expense]);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    final repository = FakeTransactionRepository(auth, categories, clock);
    var nextId = 0;
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        transactionRepositoryProvider.overrideWithValue(repository),
        transactionClockProvider.overrideWithValue(clock),
        transactionRequestIdProvider.overrideWithValue(
          () => 'request-${nextId++}',
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await categories.changes.close();
      await repository.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/transactions');
    await tester.pumpAndSettle();
    return (
      container: container,
      auth: auth,
      categories: categories,
      repository: repository,
    );
  }

  Future<void> fill(WidgetTester tester, String amount, String category) async {
    await tester.ensureVisible(find.byKey(const Key('transaction-amount')));
    await tester.enterText(find.byKey(const Key('transaction-amount')), amount);
    await tester.ensureVisible(
      find.byType(DropdownButtonFormField<String>).at(1),
    );
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text(category).last);
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('transaction-save')));
    await tester.tap(find.byKey(const Key('transaction-save')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'income/expense CRUD and shared budget/dashboard refresh read new records',
    (tester) async {
      final env = await setup(tester);
      final subscription = env.container.listen(
        financialTransactionsSnapshotProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      expect(
        (await env.container.read(financialTransactionsSnapshotProvider.future)
                as Success<List<FinancialTransaction>>)
            .value,
        isEmpty,
      );
      await tester.tap(find.byKey(const Key('transaction-add-income')));
      await tester.pumpAndSettle();
      await fill(tester, '100', 'Salary');
      await save(tester);
      expect(env.repository.documents, hasLength(1));
      expect(
        (await env.container.read(financialTransactionsSnapshotProvider.future)
                as Success<List<FinancialTransaction>>)
            .value
            .single
            .draft
            .amount,
        100,
      );
      await tester.tap(find.byKey(const Key('transaction-add-expense')));
      await tester.pumpAndSettle();
      await fill(tester, '20', 'Food');
      await save(tester);
      expect(
        (await env.container.read(financialTransactionsSnapshotProvider.future)
                as Success<List<FinancialTransaction>>)
            .value,
        hasLength(2),
      );
      await tester.tap(find.text('Xem chi tiết').first);
      await tester.pumpAndSettle();
      expect(find.text('Danh mục: Salary'), findsOneWidget);
      await tester.tap(find.text('Sửa giao dịch'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('transaction-amount')),
        '200',
      );
      await save(tester);
      expect(
        (await env.container.read(financialTransactionsSnapshotProvider.future)
                as Success<List<FinancialTransaction>>)
            .value
            .first
            .draft
            .amount,
        200,
      );
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Xóa giao dịch'));
      await tester.tap(find.text('Xóa giao dịch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa').last);
      await tester.pumpAndSettle();
      expect(
        env.container
            .read(routerProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/transactions',
      );
      expect(
        (await env.container.read(financialTransactionsSnapshotProvider.future)
                as Success<List<FinancialTransaction>>)
            .value
            .single
            .draft
            .amount,
        20,
      );
      expect(env.repository.receipts, hasLength(2));
    },
  );
  testWidgets(
    'lost network response keeps same create request id on retry, no duplicate',
    (tester) async {
      final env = await setup(tester);
      env.repository.failAfterCommitOnce = true;
      await tester.tap(find.byKey(const Key('transaction-add-income')));
      await tester.pumpAndSettle();
      await fill(tester, '100', 'Salary');
      await save(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu giao dịch.'), findsNothing);
      expect(env.repository.documents, hasLength(1));
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      await save(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(env.repository.documents, hasLength(1));
      expect(env.repository.receipts, hasLength(1));
    },
  );
  testWidgets(
    'storage rejection persists neither record nor receipt and keeps form input',
    (tester) async {
      final env = await setup(tester);
      env.repository.failure = DomainErrorCode.networkFailure;
      await tester.tap(find.byKey(const Key('transaction-add-expense')));
      await tester.pumpAndSettle();
      await fill(tester, '20', 'Food');
      await save(tester);
      expect(env.repository.documents, isEmpty);
      expect(env.repository.receipts, isEmpty);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu giao dịch.'), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('transaction-amount')))
            .controller!
            .text,
        '20',
      );
    },
  );
  testWidgets(
    'save disabled while pending and modal closes when auth identity changes',
    (tester) async {
      final env = await setup(tester);
      final pending = Completer<DomainResult<void>>();
      env.repository.pending = pending.future;
      await tester.tap(find.byKey(const Key('transaction-add-income')));
      await tester.pumpAndSettle();
      await fill(tester, '100', 'Salary');
      await tester.ensureVisible(find.byKey(const Key('transaction-save')));
      await tester.tap(find.byKey(const Key('transaction-save')));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('transaction-save')))
            .onPressed,
        isNull,
      );
      expect(env.repository.writes, 1);
      env.auth.setUser(userB);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      pending.complete(const Failure(DomainErrorCode.networkFailure));
      await tester.pumpAndSettle();
      expect(env.repository.documents, isEmpty);
    },
  );
  testWidgets('another session cannot display former transaction detail', (
    tester,
  ) async {
    final env = await setup(tester);
    await tester.tap(find.byKey(const Key('transaction-add-income')));
    await tester.pumpAndSettle();
    await fill(tester, '100', 'Salary');
    await save(tester);
    await tester.tap(find.text('Xem chi tiết'));
    await tester.pumpAndSettle();
    expect(find.text('Danh mục: Salary'), findsOneWidget);
    env.auth.setUser(userB);
    await tester.pumpAndSettle();
    expect(find.text('Danh mục: Salary'), findsNothing);
    expect(find.text('Dữ liệu không còn tồn tại.'), findsOneWidget);
    env.auth.setUser(null);
    await tester.pumpAndSettle();
    expect(
      env.container
          .read(routerProvider)
          .routeInformationProvider
          .value
          .uri
          .path,
      '/login',
    );
  });
}
