import '../support/fake_recurring_runner.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/calendar_date.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transactions_page.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import '../support/fake_transaction_repository.dart';
import '../support/fakes.dart';

class DelayedRepository extends FakeTransactionRepository {
  DelayedRepository(super.session, super.categories, super.clock);
  final requests = <Completer<DomainResult<List<FinancialTransaction>>>>[];
  @override
  Future<DomainResult<List<FinancialTransaction>>> getAll() {
    reads++;
    final request = Completer<DomainResult<List<FinancialTransaction>>>();
    requests.add(request);
    return request.future;
  }
}

FinancialTransaction record(String note) => FinancialTransaction(
  id: note,
  ownerId: 'user-a',
  requestId: note,
  draft: TransactionDraft(
    type: TransactionType.expense,
    amount: 1,
    categoryId: 'e',
    transactionDate:
        (CalendarDate.create(2026, 9, 9) as Success<CalendarDate>).value,
    note: note,
  ),
);

void main() {
  Future<DelayedRepository> setup(
    WidgetTester tester, {
    FakeAuthRepository? session,
  }) async {
    final auth = session ?? FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth);
    final repository = DelayedRepository(
      auth,
      categories,
      FixedClock(DateTime.utc(2026, 10, 8)),
    );
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        transactionRepositoryProvider.overrideWithValue(repository),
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
        child: const MaterialApp(home: Scaffold(body: TransactionsPage())),
      ),
    );
    await tester.pump();
    await tester.pump();
    repository.requests.first.complete(const Success([]));
    await tester.pumpAndSettle();
    return repository;
  }

  for (final oldFailure in [false, true]) {
    testWidgets(
      'new result survives old ${oldFailure ? 'failure' : 'success'} completion',
      (tester) async {
        final repo = await setup(tester);
        await tester.enterText(
          find.byKey(const Key('transaction-search-keyword')),
          'old',
        );
        await tester.pump();
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('transaction-search-keyword')),
          'new',
        );
        await tester.pump();
        await tester.pump();
        expect(repo.requests.length, 3);
        repo.requests[2].complete(Success([record('new')]));
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (widget) => widget is Text && widget.data == 'new',
          ),
          findsOneWidget,
        );
        repo.requests[1].complete(
          oldFailure
              ? const Failure(DomainErrorCode.networkFailure)
              : Success([record('old')]),
        );
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (widget) => widget is Text && widget.data == 'new',
          ),
          findsOneWidget,
        );
        expect(find.text('old'), findsNothing);
        expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsNothing);
      },
    );
  }
  testWidgets(
    'invalid dates do not query; error, empty, reset and load failure are distinct',
    (tester) async {
      final repo = await setup(tester);
      await tester.tap(find.byTooltip('Bộ lọc giao dịch'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('transaction-filter-from')),
        '2026-02-30',
      );
      await tester.pumpAndSettle();
      expect(repo.reads, 1);
      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Ngày không hợp lệ.'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa bộ lọc'));
      await tester.pump();
      await tester.pump();
      // The previous family has been disposed, so resetting performs a fresh read.
      repo.requests.last.complete(const Success([]));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có giao dịch.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('transaction-search-keyword')),
        'none',
      );
      await tester.pump();
      await tester.pump();
      repo.requests.last.complete(const Success([]));
      await tester.pumpAndSettle();
      expect(find.text('Không có giao dịch phù hợp.'), findsOneWidget);
      await tester.tap(find.byTooltip('Làm mới giao dịch'));
      await tester.pump();
      await tester.pump();
      repo.requests.last.complete(
        const Failure(DomainErrorCode.networkFailure),
      );
      await tester.pumpAndSettle();
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.text('Không có giao dịch phù hợp.'), findsNothing);
    },
  );
  testWidgets('auth switch during search clears previous user response', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final repo = await setup(tester, session: auth);
    await tester.enterText(
      find.byKey(const Key('transaction-search-keyword')),
      'private',
    );
    await tester.pump();
    await tester.pump();
    final oldRequest = repo.requests.last;
    auth.setUser(userB);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    oldRequest.complete(Success([record('private')]));
    repo.requests.last.complete(const Success([]));
    await tester.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    expect(find.text('Chưa có giao dịch.'), findsOneWidget);
  });
  testWidgets(
    'refresh of the same filter ignores its earlier pending response',
    (tester) async {
      final repo = await setup(tester);
      await tester.enterText(
        find.byKey(const Key('transaction-search-keyword')),
        'match',
      );
      await tester.pump();
      await tester.pump();
      final old = repo.requests.last;
      await tester.tap(find.byTooltip('Làm mới giao dịch'));
      await tester.pump();
      await tester.pump();
      repo.requests.last.complete(Success([record('match new')]));
      await tester.pumpAndSettle();
      old.complete(Success([record('match old')]));
      await tester.pumpAndSettle();
      expect(find.text('match new'), findsOneWidget);
      expect(find.text('match old'), findsNothing);
    },
  );
  testWidgets('changing filter hides earlier visible results while loading', (
    tester,
  ) async {
    final repo = await setup(tester);
    await tester.enterText(
      find.byKey(const Key('transaction-search-keyword')),
      'first',
    );
    await tester.pump();
    await tester.pump();
    repo.requests.last.complete(Success([record('first result')]));
    await tester.pumpAndSettle();
    expect(find.text('first result'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('transaction-search-keyword')),
      'second',
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('first result'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.requests.last.complete(const Success([]));
    await tester.pumpAndSettle();
  });
}
