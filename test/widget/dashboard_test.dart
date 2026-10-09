import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/presentation/dashboard_page.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_formatting.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';

class DelayedDashboardRepository extends FakeTransactionRepository {
  DelayedDashboardRepository(super.session, super.categories, super.clock);
  final requests = <Completer<DomainResult<List<FinancialTransaction>>>>[];
  @override
  Future<DomainResult<List<FinancialTransaction>>> getAll() {
    reads++;
    final request = Completer<DomainResult<List<FinancialTransaction>>>();
    requests.add(request);
    return request.future;
  }
}

FinancialTransaction record(
  String id,
  int amount, {
  int month = 10,
  int day = 8,
  String owner = 'user-a',
  TransactionType type = TransactionType.expense,
}) => FinancialTransaction(
  id: id,
  ownerId: owner,
  requestId: id,
  draft: TransactionDraft(
    type: type,
    amount: amount,
    categoryId: 'e',
    categoryName: 'Điện',
    transactionDate:
        (CalendarDate.create(2026, month, day) as Success<CalendarDate>).value,
    note: '',
  ),
);

void main() {
  Future<
    ({
      ProviderContainer container,
      FakeAuthRepository auth,
      DelayedDashboardRepository repository,
    })
  >
  setup(WidgetTester tester) async {
    final auth = FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    final repository = DelayedDashboardRepository(auth, categories, clock);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        transactionRepositoryProvider.overrideWithValue(repository),
        transactionClockProvider.overrideWithValue(clock),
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
        child: const MaterialApp(home: Scaffold(body: DashboardPage())),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (container: container, auth: auth, repository: repository);
  }

  Future<void> complete(
    WidgetTester tester,
    DelayedDashboardRepository repository,
    List<FinancialTransaction> records,
  ) async {
    repository.requests.last.complete(Success(records));
    await tester.pumpAndSettle();
  }

  String value(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;
  testWidgets(
    'loading has no fake totals; cards, negative difference, chart and comparison',
    (tester) async {
      final env = await setup(tester);
      expect(find.byKey(const Key('dashboard-income')), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await complete(tester, env.repository, [
        record('i', 100, type: TransactionType.income),
        record('e', 600),
        record('prev', 400, month: 9),
      ]);
      expect(value(tester, 'dashboard-income'), formatTransactionVnd(100));
      expect(value(tester, 'dashboard-expense'), formatTransactionVnd(600));
      expect(value(tester, 'dashboard-difference'), formatTransactionVnd(-500));
      expect(find.text('Chênh lệch Thu – Chi'), findsOneWidget);
      expect(find.textContaining('số dư ngân hàng'), findsNothing);
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Chi tăng 50% so với tháng trước.'), findsOneWidget);
    },
  );
  for (final oldFailure in [false, true]) {
    testWidgets(
      'latest filter survives old ${oldFailure ? 'error' : 'success'} response',
      (tester) async {
        final env = await setup(tester);
        await complete(tester, env.repository, [record('initial', 600)]);
        await tester.enterText(find.byKey(const Key('dashboard-month')), '9');
        await tester.pump();
        await tester.pump();
        final old = env.repository.requests.last;
        expect(find.byKey(const Key('dashboard-expense')), findsNothing);
        await tester.enterText(find.byKey(const Key('dashboard-month')), '8');
        await tester.pump();
        await tester.pump();
        await complete(tester, env.repository, [record('new', 700, month: 8)]);
        old.complete(
          oldFailure
              ? const Failure(DomainErrorCode.networkFailure)
              : Success([record('old', 900, month: 9)]),
        );
        await tester.pumpAndSettle();
        expect(value(tester, 'dashboard-expense'), formatTransactionVnd(700));
        expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsNothing);
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: find.byKey(const Key('dashboard-month')),
                  matching: find.byType(EditableText),
                ),
              )
              .controller
              .text,
          '8',
        );
      },
    );
  }
  testWidgets(
    'empty/zero-expense state is separate from load error and retry',
    (tester) async {
      final env = await setup(tester);
      await complete(tester, env.repository, []);
      expect(find.text('Chưa có giao dịch trong kỳ này.'), findsOneWidget);
      expect(find.text('Chưa có dữ liệu chi tiêu.'), findsOneWidget);
      expect(find.byType(PieChart), findsNothing);
      await tester.tap(find.byTooltip('Làm mới Dashboard'));
      await tester.pump();
      await tester.pump();
      env.repository.requests.last.complete(
        const Failure(DomainErrorCode.networkFailure),
      );
      await tester.pumpAndSettle();
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.byKey(const Key('dashboard-income')), findsNothing);
      expect(find.byKey(const Key('dashboard-expense')), findsNothing);
      expect(find.text('Chưa có dữ liệu chi tiêu.'), findsNothing);
      await tester.tap(find.text('Thử lại'));
      await tester.pump();
      await tester.pump();
      await complete(tester, env.repository, [
        record('income', 100, type: TransactionType.income),
      ]);
      expect(value(tester, 'dashboard-income'), formatTransactionVnd(100));
      expect(value(tester, 'dashboard-expense'), formatTransactionVnd(0));
      expect(find.text('Chưa có dữ liệu chi tiêu.'), findsOneWidget);
      expect(find.text('Chưa có giao dịch trong kỳ này.'), findsNothing);
    },
  );
  testWidgets(
    'range equality inclusive; invalid range does not query or accept pending older results',
    (tester) async {
      final env = await setup(tester);
      await complete(tester, env.repository, []);
      await tester.tap(
        find.byType(DropdownButtonFormField<DashboardFilterMode>),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo khoảng ngày').last);
      await tester.pump();
      await tester.pump();
      await complete(tester, env.repository, []);
      await tester.enterText(
        find.byKey(const Key('dashboard-from')),
        '2026-10-09',
      );
      await tester.pump();
      await tester.pump();
      final old = env.repository.requests.last;
      final reads = env.repository.reads;
      await tester.enterText(
        find.byKey(const Key('dashboard-to')),
        '2026-10-08',
      );
      await tester.pumpAndSettle();
      expect(env.repository.reads, reads);
      expect(
        find.text('Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.'),
        findsOneWidget,
      );
      old.complete(Success([record('old', 999)]));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard-expense')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('dashboard-from')),
        '2026-10-08',
      );
      await tester.pump();
      await tester.pump();
      await complete(tester, env.repository, [
        record('inside', 500),
        record('outside', 700, day: 7),
      ]);
      expect(value(tester, 'dashboard-expense'), formatTransactionVnd(500));
    },
  );
  testWidgets(
    'auth change and same-filter refresh ignore earlier request completion',
    (tester) async {
      final env = await setup(tester);
      await complete(tester, env.repository, [record('a', 100)]);
      await tester.tap(find.byTooltip('Làm mới Dashboard'));
      await tester.pump();
      await tester.pump();
      final old = env.repository.requests.last;
      env.auth.setUser(userB);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await complete(tester, env.repository, [
        record('b', 200, owner: 'user-b'),
      ]);
      old.complete(Success([record('a', 999)]));
      await tester.pumpAndSettle();
      expect(value(tester, 'dashboard-expense'), formatTransactionVnd(200));
      env.auth.setUser(null);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard-expense')), findsNothing);
    },
  );
  testWidgets('financial revision reloads current dashboard after mutations', (
    tester,
  ) async {
    final env = await setup(tester);
    await complete(tester, env.repository, [record('a', 100)]);
    env.container.read(financialDataRevisionProvider.notifier).changed();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('dashboard-expense')), findsNothing);
    await complete(tester, env.repository, [record('a', 300)]);
    expect(value(tester, 'dashboard-expense'), formatTransactionVnd(300));
  });
}
