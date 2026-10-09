import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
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
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_ports.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_controller.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/presentation/report_providers.dart';
import '../support/fakes.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fake_recurring_runner.dart';
import '../support/fake_report_services.dart';

class FakePdfGenerator implements ReportGenerator {
  int calls = 0;
  ReportData? data;
  Future<DomainResult<GeneratedReport>>? pending;
  @override
  Future<DomainResult<GeneratedReport>> generate(ReportData data) async {
    calls++;
    this.data = data;
    if (pending != null) return pending!;
    return Success(
      GeneratedReport(
        format: ReportFormat.pdf,
        bytes: Uint8List.fromList([37, 80, 68, 70]),
      ),
    );
  }
}

void main() {
  Future<
    ({
      ProviderContainer container,
      FakeAuthRepository auth,
      FakeReportArtifactRepository artifacts,
      FakeReportFileActions actions,
      FakeTransactionRepository transactions,
      FakePdfGenerator pdf,
    })
  >
  setup(WidgetTester tester) async {
    final auth = FakeAuthRepository(userA);
    final ownCategories = FakeCategoryRepository(auth)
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
          name: 'Lương',
          type: CategoryType.income,
        ),
      ]);
    final clock = FixedClock(DateTime.utc(2026, 10, 8, 2));
    final transactions = FakeTransactionRepository(auth, ownCategories, clock);
    for (var index = 0; index < 15; index++) {
      transactions.seed(
        'user-a',
        '$index',
        TransactionDraft(
          type: TransactionType.expense,
          amount: 100,
          categoryId: 'e',
          categoryName: 'Điện',
          transactionDate: clock.today(),
          note: 'Tiền điện $index',
        ),
      );
    }
    final artifacts = FakeReportArtifactRepository(),
        actions = FakeReportFileActions(),
        pdf = FakePdfGenerator();
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(ownCategories),
        transactionRepositoryProvider.overrideWithValue(transactions),
        transactionClockProvider.overrideWithValue(clock),
        reportArtifactRepositoryProvider.overrideWithValue(artifacts),
        reportFileActionsProvider.overrideWithValue(actions),
        pdfReportGeneratorProvider.overrideWithValue(pdf),
        transactionRequestIdProvider.overrideWithValue(() => 'report-1'),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await ownCategories.changes.close();
      await transactions.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/reports');
    await tester.pumpAndSettle();
    return (
      container: container,
      auth: auth,
      artifacts: artifacts,
      actions: actions,
      transactions: transactions,
      pdf: pdf,
    );
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> export(WidgetTester tester) async {
    await show(tester, find.byKey(const Key('report-export')));
    await tester.tap(find.byKey(const Key('report-export')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'export full CSV, open paginated file and share; preview does not limit export',
    (tester) async {
      final env = await setup(tester);
      await export(tester);
      final artifact = env.container.read(reportControllerProvider).artifact!;
      expect(Csv().decode(utf8.decode(artifact.content.bytes)).length, 16);
      await show(tester, find.byKey(const Key('report-open')));
      await tester.tap(find.byKey(const Key('report-open')));
      await tester.pumpAndSettle();
      expect(find.text('Báo cáo CSV · 15 giao dịch'), findsOneWidget);
      expect(find.byType(PaginatedDataTable), findsOneWidget);
      await tester.tap(find.byType(BackButton).last);
      await tester.pumpAndSettle();
      await show(tester, find.byKey(const Key('report-share')));
      await tester.tap(find.byKey(const Key('report-share')));
      await tester.pumpAndSettle();
      expect(env.actions.calls, 1);
      expect(find.text('Đã chia sẻ file.'), findsOneWidget);
    },
  );
  testWidgets(
    'invalid range and create failure have no success artifact; retry works',
    (tester) async {
      final env = await setup(tester);
      await tester.enterText(
        find.byKey(const Key('report-from')),
        '2026-10-09',
      );
      await export(tester);
      expect(env.artifacts.saves, 0);
      expect(find.byKey(const Key('report-open')), findsNothing);
      expect(
        find.text('Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('report-from')));
      await tester.enterText(
        find.byKey(const Key('report-from')),
        '2026-10-01',
      );
      env.artifacts.failure = DomainErrorCode.reportCreateFailure;
      await export(tester);
      expect(env.container.read(reportControllerProvider).artifact, isNull);
      expect(find.textContaining('Đã tạo file:'), findsNothing);
      expect(
        find.text('Không thể lưu file báo cáo. Vui lòng thử lại.'),
        findsOneWidget,
      );
      env.artifacts.failure = null;
      await export(tester);
      expect(env.container.read(reportControllerProvider).artifact, isNotNull);
    },
  );
  testWidgets(
    'choose PDF, disable export while pending and clear stale result on user switch',
    (tester) async {
      final env = await setup(tester);
      await tester.ensureVisible(find.byKey(const Key('report-format')));
      await tester.tap(find.byKey(const Key('report-format')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PDF').last);
      await tester.pumpAndSettle();
      final pending = Completer<DomainResult<GeneratedReport>>();
      env.pdf.pending = pending.future;
      await tester.ensureVisible(find.byKey(const Key('report-export')));
      await tester.tap(find.byKey(const Key('report-export')));
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('report-export')))
            .onPressed,
        isNull,
      );
      expect(env.pdf.calls, 1);
      expect(env.pdf.data!.rows.length, 15);
      env.auth.setUser(userB);
      await tester.pump();
      await tester.pump();
      pending.complete(
        Success(
          GeneratedReport(
            format: ReportFormat.pdf,
            bytes: Uint8List.fromList([37, 80, 68, 70]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(env.artifacts.saves, 0);
      expect(env.container.read(reportControllerProvider).artifact, isNull);
      expect(find.byKey(const Key('report-share')), findsNothing);
    },
  );
  testWidgets(
    'type/category AND, filter change clears artifact, share failure is retryable',
    (tester) async {
      final env = await setup(tester);
      await export(tester);
      await tester.ensureVisible(find.byKey(const Key('report-type')));
      await tester.tap(find.byKey(const Key('report-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu').last);
      await tester.pumpAndSettle();
      expect(env.container.read(reportControllerProvider).artifact, isNull);
      await export(tester);
      final artifact = env.container.read(reportControllerProvider).artifact!;
      expect(Csv().decode(utf8.decode(artifact.content.bytes)).length, 1);
      env.actions.failure = DomainErrorCode.reportShareFailure;
      await show(tester, find.byKey(const Key('report-share')));
      await tester.tap(find.byKey(const Key('report-share')));
      await tester.pumpAndSettle();
      expect(
        find.text('Không thể chia sẻ file. Vui lòng thử lại hoặc mở file.'),
        findsOneWidget,
      );
      expect(env.container.read(reportControllerProvider).artifact, isNotNull);
      env.actions.failure = null;
      await show(tester, find.byKey(const Key('report-share')));
      await tester.tap(find.byKey(const Key('report-share')));
      await tester.pumpAndSettle();
      expect(env.actions.calls, 2);
      expect(find.text('Đã chia sẻ file.'), findsOneWidget);
    },
  );
}
