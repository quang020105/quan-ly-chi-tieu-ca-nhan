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
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_providers.dart';
import '../support/fake_savings_contribution_repository.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fakes.dart';

const goal = SavingsGoal(
  id: 'g',
  ownerId: 'user-a',
  name: 'Goal',
  targetAmount: 100,
  savedAmount: 0,
);

void main() {
  Future<ProviderContainer> openDetail(
    WidgetTester tester,
    FakeAuthRepository auth,
    FakeSavingsGoalRepository goals,
    FakeSavingsContributionRepository contributions,
  ) async {
    final categories = FakeCategoryRepository(auth);
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        savingsGoalRepositoryProvider.overrideWithValue(goals),
        savingsContributionRepositoryProvider.overrideWithValue(contributions),
        savingsClockProvider.overrideWithValue(
          FixedClock(DateTime.utc(2026, 10, 8, 2)),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await goals.changes.close();
      await categories.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/savings-goals/g');
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> submit(WidgetTester tester, String amount) async {
    await tester.ensureVisible(find.byKey(const Key('contribution-amount')));
    await tester.enterText(
      find.byKey(const Key('contribution-amount')),
      amount,
    );
    await tester.ensureVisible(find.byKey(const Key('contribution-add')));
    await tester.tap(find.byKey(const Key('contribution-add')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'contribution form validation, 0/50/100 percent, history and reload',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)..seed(goal);
      final contributions = FakeSavingsContributionRepository(goals);
      final container = await openDetail(tester, auth, goals, contributions);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Chưa có đóng góp.'), findsOneWidget);
      await submit(tester, '');
      expect(find.text('Vui lòng nhập số tiền đóng góp.'), findsOneWidget);
      await submit(tester, '0');
      expect(find.text('Số tiền phải từ 1 VND.'), findsOneWidget);
      await submit(tester, '0.5');
      expect(
        find.text('Số tiền đóng góp phải là số nguyên VND.'),
        findsOneWidget,
      );
      expect(contributions.writes, 0);
      await submit(tester, '50');
      final entryId =
          (goals.contributionDocuments['user-a/g']!['entries'] as Map)
              .keys
              .single;
      final historyKey = ValueKey('contribution-$entryId');
      expect(find.text('50%'), findsOneWidget);
      expect(find.byKey(historyKey), findsOneWidget);
      expect(find.text('08/10/2026 09:00'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('contribution-amount')))
            .controller!
            .text,
        isEmpty,
      );
      container.read(routerProvider).go('/categories');
      await tester.pumpAndSettle();
      container.read(routerProvider).go('/savings-goals/g');
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      expect(find.byKey(historyKey), findsOneWidget);
      expect(contributions.writes, 1);
      await submit(tester, '50');
      expect(find.text('100%'), findsOneWidget);
      expect(goals.contributionDocuments['user-a/g']!['entries'], hasLength(2));
    },
  );
  testWidgets(
    'storage failure keeps input and does not show saved contribution',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)..seed(goal);
      final contributions = FakeSavingsContributionRepository(goals)
        ..failure = DomainErrorCode.networkFailure;
      // Allow initial history read; fail only after detail has rendered.
      contributions.failure = null;
      await openDetail(tester, auth, goals, contributions);
      contributions.failure = DomainErrorCode.networkFailure;
      await submit(tester, '50');
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.text('Đã ghi nhận đóng góp.'), findsNothing);
      expect(goals.contributionDocuments, isEmpty);
      expect(goals.documents['user-a/g']!['savedAmount'], 0);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('contribution-amount')))
            .controller!
            .text,
        '50',
      );
    },
  );
  testWidgets('pending contribution disables duplicate submissions', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final goals = FakeSavingsGoalRepository(auth)..seed(goal);
    final pending = Completer<DomainResult<void>>();
    final contributions = FakeSavingsContributionRepository(goals)
      ..pending = pending.future;
    await openDetail(tester, auth, goals, contributions);
    await tester.ensureVisible(find.byKey(const Key('contribution-amount')));
    await tester.enterText(find.byKey(const Key('contribution-amount')), '50');
    await tester.ensureVisible(find.byKey(const Key('contribution-add')));
    await tester.tap(find.byKey(const Key('contribution-add')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('contribution-add')))
          .onPressed,
      isNull,
    );
    expect(contributions.writes, 1);
    pending.complete(const Failure(DomainErrorCode.networkFailure));
    await tester.pumpAndSettle();
    expect(find.text('Đã ghi nhận đóng góp.'), findsNothing);
    expect(goals.contributionDocuments, isEmpty);
  });
  testWidgets('history and form vanish when user changes or signs out', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final goals = FakeSavingsGoalRepository(auth)..seed(goal);
    final contributions = FakeSavingsContributionRepository(goals);
    final container = await openDetail(tester, auth, goals, contributions);
    await submit(tester, '50');
    final entryId = (goals.contributionDocuments['user-a/g']!['entries'] as Map)
        .keys
        .single;
    auth.setUser(userB);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('contribution-$entryId')), findsNothing);
    expect(find.byKey(const Key('contribution-amount')), findsNothing);
    auth.setUser(null);
    await tester.pumpAndSettle();
    expect(
      container.read(routerProvider).routeInformationProvider.value.uri.path,
      '/login',
    );
  });
  testWidgets(
    'lost save acknowledgement retains form request ID; retry adds money once',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)..seed(goal);
      final contributions = FakeSavingsContributionRepository(goals)
        ..failAfterCommitOnce = true;
      await openDetail(tester, auth, goals, contributions);
      await submit(tester, '50');
      expect(find.text('Đã ghi nhận đóng góp.'), findsNothing);
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(goals.contributionDocuments['user-a/g']!['entries'], hasLength(1));
      final firstId =
          (goals.contributionDocuments['user-a/g']!['entries'] as Map)
              .keys
              .single;
      await submit(tester, '50');
      expect(find.text('50%'), findsOneWidget);
      expect(goals.documents['user-a/g']!['savedAmount'], 50);
      expect(
        (goals.contributionDocuments['user-a/g']!['entries'] as Map).keys,
        [firstId],
      );
      expect(find.text('Đã ghi nhận đóng góp.'), findsOneWidget);
      await submit(tester, '50'); // New intentional action gets a fresh ID.
      expect(find.text('100%'), findsOneWidget);
      expect(goals.contributionDocuments['user-a/g']!['entries'], hasLength(2));
    },
  );
}
