import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/bootstrap.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/presentation/date_input_field.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/utils/form_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_validation.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_date_validator.dart';
import '../support/full_app_fixture.dart';
import '../support/fakes.dart';

void main() {
  for (final flow in [
    ('/savings-goals', 'goal-add', 'Chọn Thời hạn (tùy chọn)'),
    ('/transactions', 'transaction-add-expense', 'Chọn Ngày giao dịch'),
    ('/recurring', 'recurring-add', 'Chọn Ngày đến hạn tiếp theo'),
  ]) {
    testWidgets(
      'switching account closes editor and DatePicker together: ${flow.$1}',
      (tester) async {
        final f = FullAppFixture(signedIn: true);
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
        container.read(routerProvider).go(flow.$1);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key(flow.$2)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip(flow.$3));
        await tester.tap(find.byTooltip(flow.$3));
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        f.auth.setUser(userB);
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('bootstrap: loading → real error → retry → application', (
    tester,
  ) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      AppBootstrap(
        initialize: () {
          calls++;
          return calls == 1 ? pending.future : Future.value();
        },
        child: const MaterialApp(
          locale: Locale('en'),
          home: Text('Application ready'),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Application ready'), findsNothing);
    pending.completeError(StateError('Unavailable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể khởi tạo Firebase'), findsOneWidget);
    expect(find.text('Application ready'), findsNothing);
    await tester.tap(find.byKey(const Key('bootstrap-retry')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Application ready'), findsOneWidget);
  });

  testWidgets(
    'DatePicker uses Vietnamese, current Vietnam date and transaction upper bound',
    (tester) async {
      final f = FullAppFixture();
      addTearDown(f.close);
      final text = TextEditingController(text: '2026-10-08');
      addTearDown(text.dispose);
      final form = GlobalKey<FormState>();
      String? changed;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('vi'),
          supportedLocales: const [Locale('vi')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Scaffold(
            body: Form(
              key: form,
              child: Column(
                children: [
                  DateInputField(
                    fieldKey: const Key('date'),
                    controller: text,
                    label: 'Ngày giao dịch',
                    initialDate: f.clock.today(),
                    lastDate: f.clock.today(),
                    validator: (raw) => validationMessage(
                      const TransactionDateValidator().validate(
                        raw,
                        f.clock.today(),
                      ),
                    ),
                    onChanged: (value) => changed = value,
                  ),
                  FilledButton(
                    onPressed: () => form.currentState!.validate(),
                    child: const Text('Lưu'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).keyboardType,
        TextInputType.datetime,
      );
      await tester.tap(find.byTooltip('Chọn Ngày giao dịch'));
      await tester.pumpAndSettle();
      final dialog = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(dialog.currentDate, DateTime(2026, 10, 8));
      expect(dialog.lastDate, DateTime(2026, 10, 8));
      await tester.tap(find.text('7').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(text.text, '2026-10-07');
      expect(changed, '2026-10-07');
      await tester.enterText(find.byKey(const Key('date')), '2026-10-09');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ngày giao dịch không được'), findsOneWidget);
    },
  );

  testWidgets(
    'optional deadline stays optional; calendar UI does not restrict manual year',
    (tester) async {
      final f = FullAppFixture();
      addTearDown(f.close);
      final text = TextEditingController();
      addTearDown(text.dispose);
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Form(
              key: form,
              child: DateInputField(
                fieldKey: const Key('deadline'),
                controller: text,
                label: 'Thời hạn (tùy chọn)',
                initialDate: f.clock.today(),
                validator: (raw) =>
                    validationMessage(validateGoalDeadline(raw)),
              ),
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), isTrue);
      await tester.enterText(find.byKey(const Key('deadline')), '12000-12-31');
      expect(form.currentState!.validate(), isTrue);
      await tester.tap(find.byTooltip('Chọn Thời hạn (tùy chọn)'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DatePickerDialog>(find.byType(DatePickerDialog))
            .lastDate
            .year,
        12000,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(text.text, '12000-12-31');
    },
  );

  for (final size in [const Size(320, 640), const Size(1280, 900)]) {
    testWidgets(
      'five tabs and feature forms fit ${size.width.toInt()}px at large text',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.8;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final f = FullAppFixture(signedIn: true);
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
        for (final path in [
          '/dashboard',
          '/transactions',
          '/budgets',
          '/savings-goals',
          '/settings',
          '/profile',
          '/categories',
          '/recurring',
          '/reports',
        ]) {
          container.read(routerProvider).go(path);
          await tester.pumpAndSettle();
          expect(find.byType(NavigationDestination), findsNWidgets(5));
          expect(tester.takeException(), isNull, reason: path);
        }
        for (final entry in [
          ('/categories', 'Thêm danh mục'),
          ('/transactions', 'Thêm Chi'),
          ('/budgets', 'Lập ngân sách'),
          ('/savings-goals', 'Tạo mục tiêu'),
          ('/recurring', 'Tạo lịch'),
        ]) {
          container.read(routerProvider).go(entry.$1);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text(entry.$2));
          await tester.pumpAndSettle();
          await tester.tap(find.text(entry.$2));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '${entry.$1} form');
          await tester.ensureVisible(find.text('Hủy'));
          await tester.tap(find.text('Hủy'));
          await tester.pumpAndSettle();
        }
      },
    );
  }

  testWidgets(
    'settings navigation has labeled controls and Android tap targets',
    (tester) async {
      final semantics = tester.ensureSemantics();
      // Flutter verifies outstanding handles before test-level tearDown.
      final f = FullAppFixture(signedIn: true);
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
      await tester.tap(find.byKey(const Key('nav-settings')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        4,
      );
      expect(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.byKey(const Key('settings-profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile-email')), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-profile')), findsOneWidget);
      semantics.dispose();
    },
  );

  testWidgets(
    'initial Dashboard storage failure remains error; retry restores empty state',
    (tester) async {
      final f = FullAppFixture(signedIn: true)
        ..financial.failure = DomainErrorCode.networkFailure;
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
      expect(find.byKey(const Key('dashboard-income')), findsNothing);
      expect(find.text('Thử lại'), findsOneWidget);
      f.financial.failure = null;
      await tester.ensureVisible(find.text('Thử lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard-income')), findsOneWidget);
      expect(find.text('Chưa có giao dịch trong kỳ này.'), findsOneWidget);
    },
  );
}
