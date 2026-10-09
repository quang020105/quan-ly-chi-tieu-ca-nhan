import 'dart:convert';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_controller.dart';
import '../support/full_app_fixture.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, Finder field, String label) async {
  await tapVisible(tester, field);
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String key, String value) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(find.byKey(Key(key)), value);
  await tester.pumpAndSettle();
}

void expectTotals(WidgetTester tester, {required String expense}) {
  expect(
    tester.widget<Text>(find.byKey(const Key('dashboard-income'))).data,
    '0 ₫',
  );
  expect(
    tester.widget<Text>(find.byKey(const Key('dashboard-expense'))).data,
    expense,
  );
}

void main() {
  testWidgets('demo: login → category → expense/search → budget/dashboard → savings '
      '→ recurring → CSV/PDF → logout (16 required steps)', (tester) async {
    // A large test viewport lets us assert all dashboard cards in the same frame.
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final f = FullAppFixture();
    final container = f.createContainer();
    addTearDown(() async {
      container.dispose();
      await f.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Login lands on the production Dashboard route.
    await enter(tester, 'auth-email', 'demo@example.com');
    await enter(tester, 'auth-password', 'test-password');
    await tapVisible(tester, find.byKey(const Key('auth-submit')));
    expect(
      container.read(routerProvider).routeInformationProvider.value.uri.path,
      '/dashboard',
    );
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expectTotals(tester, expense: '0 ₫');

    // 2. Create an expense category through Settings.
    await tapVisible(tester, find.byKey(const Key('nav-settings')));
    await tapVisible(tester, find.byKey(const Key('settings-categories')));
    await tapVisible(tester, find.text('Thêm danh mục'));
    await enter(tester, 'category-name', 'Điện sinh hoạt');
    await choose(tester, find.byKey(const Key('category-type')), 'Chi');
    await tapVisible(tester, find.byKey(const Key('category-save')));
    expect(f.categories.records.single.ownerId, 'user-a');

    // 3. Add expense. Repeated save is also exercised in session_and_save_retry.
    await tapVisible(tester, find.byKey(const Key('nav-transactions')));
    await tapVisible(tester, find.byKey(const Key('transaction-add-expense')));
    await enter(tester, 'transaction-amount', '200000');
    await choose(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is DropdownButtonFormField<String> &&
            w.key.toString().contains('transaction-category-'),
      ),
      'Điện sinh hoạt',
    );
    await enter(tester, 'transaction-note', 'Thanh toán tiền điện tháng 10');
    await tapVisible(tester, find.byKey(const Key('transaction-save')));
    expect(f.financial.documents.length, 1);
    expect(find.text('Thanh toán tiền điện tháng 10'), findsOneWidget);

    // 4. Case-insensitive partial search.
    await enter(tester, 'transaction-search-keyword', 'ĐiỆn');
    expect(find.text('Thanh toán tiền điện tháng 10'), findsOneWidget);
    await enter(tester, 'transaction-search-keyword', 'không khớp');
    expect(find.text('Không có giao dịch phù hợp.'), findsOneWidget);
    await tapVisible(tester, find.byTooltip('Xóa bộ lọc'));

    // 5–6. Create budget; expense is included in spent.
    await tapVisible(tester, find.byKey(const Key('nav-budgets')));
    await tapVisible(tester, find.byKey(const Key('budget-add')));
    await choose(tester, find.byKey(const Key('budget-scope')), 'Tất cả Chi');
    await enter(tester, 'budget-limit', '1000000');
    await tapVisible(tester, find.byKey(const Key('budget-save')));
    expect(find.text('Đã chi: 200.000 ₫'), findsOneWidget);

    // 7. Dashboard reflects the same transaction store.
    await tapVisible(tester, find.byKey(const Key('nav-dashboard')));
    expectTotals(tester, expense: '200.000 ₫');

    // 8–10. Goal, contribution, progress; financial totals/budget stay unchanged.
    await tapVisible(tester, find.byKey(const Key('nav-savings')));
    await tapVisible(tester, find.byKey(const Key('goal-add')));
    await enter(tester, 'goal-name', 'Mua máy tính');
    await enter(tester, 'goal-target', '1000000');
    await tapVisible(tester, find.byKey(const Key('goal-save')));
    await tapVisible(tester, find.text('Xem chi tiết'));
    await enter(tester, 'contribution-amount', '500000');
    await tapVisible(tester, find.byKey(const Key('contribution-add')));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Chưa có đóng góp.'), findsNothing);
    expect(f.financial.documents.length, 1);
    await tapVisible(tester, find.byKey(const Key('nav-dashboard')));
    expectTotals(tester, expense: '200.000 ₫');
    await tapVisible(tester, find.byKey(const Key('nav-budgets')));
    expect(find.text('Đã chi: 200.000 ₫'), findsOneWidget);

    // 11–12. Create due recurring expense; the real processor runs after save.
    await tapVisible(tester, find.byKey(const Key('nav-transactions')));
    await tapVisible(tester, find.text('Định kỳ'));
    await tapVisible(tester, find.byKey(const Key('recurring-add')));
    await choose(tester, find.byKey(const Key('recurring-type')), 'Chi');
    await enter(tester, 'recurring-amount', '50000');
    await choose(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is DropdownButtonFormField<String> &&
            w.key.toString().contains('recurring-category-'),
      ),
      'Điện sinh hoạt',
    );
    await enter(tester, 'recurring-due', '2026-10-08');
    await enter(tester, 'recurring-note', 'Chi định kỳ tiền điện');
    await tapVisible(tester, find.byKey(const Key('recurring-save')));
    expect(f.financial.documents.length, 2);
    expect(f.recurring.processed.length, 1);
    await tapVisible(tester, find.byTooltip('Xử lý giao dịch đến hạn'));
    expect(
      f.financial.documents.length,
      2,
      reason: 'Same occurrence cannot duplicate',
    );

    // 13. Recurring output is an ordinary financial transaction.
    await tapVisible(tester, find.byKey(const Key('nav-dashboard')));
    expectTotals(tester, expense: '250.000 ₫');
    await tapVisible(tester, find.byKey(const Key('nav-budgets')));
    expect(find.text('Đã chi: 250.000 ₫'), findsOneWidget);

    // 14. CSV uses the real generator; file/share ports only are fakes.
    await tapVisible(tester, find.byKey(const Key('nav-settings')));
    await tapVisible(tester, find.byKey(const Key('settings-reports')));
    await tapVisible(tester, find.byKey(const Key('report-export')));
    final csvFile = container.read(reportControllerProvider).artifact!;
    final rows = Csv().decode(utf8.decode(csvFile.content.bytes));
    expect(rows.length, 3);
    expect(rows.first, [
      'Ngày giao dịch',
      'Loại',
      'Danh mục',
      'Số tiền',
      'Ghi chú',
    ]);
    expect(rows.skip(1).map((row) => row[3]).toSet(), {'200000', '50000'});
    await tapVisible(tester, find.byKey(const Key('report-open')));
    expect(find.text('Báo cáo CSV · 2 giao dịch'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('report-share')));
    expect(f.shares.calls, 1);

    // 15. Real PDF generator with bundled Vietnamese fonts.
    await choose(tester, find.byKey(const Key('report-format')), 'PDF');
    await tapVisible(tester, find.byKey(const Key('report-export')));
    final pdfFile = container.read(reportControllerProvider).artifact;
    expect(pdfFile, isNotNull);
    expect(ascii.decode(pdfFile!.content.bytes.take(4).toList()), '%PDF');
    expect(pdfFile.content.bytes.length, greaterThan(1000));

    // 16. Logout clears the session, exported artifact and protected UI.
    await tapVisible(tester, find.byTooltip('Đăng xuất'));
    expect(f.auth.currentUser, isNull);
    expect(container.read(reportControllerProvider).artifact, isNull);
    expect(find.byKey(const Key('auth-submit')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
