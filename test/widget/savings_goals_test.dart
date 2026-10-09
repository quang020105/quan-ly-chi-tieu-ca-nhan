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
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_form.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_progress.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_providers.dart';
import '../support/fake_savings_goal_repository.dart';
import '../support/fake_savings_contribution_repository.dart';
import '../support/fakes.dart';

const savedGoal = SavingsGoal(
  id: 'a',
  ownerId: 'user-a',
  name: 'Mua xe',
  targetAmount: 1000000,
  savedAmount: 250000,
);

void main() {
  testWidgets('goal form requires name and integer target; deadline optional', (
    tester,
  ) async {
    String? submittedTarget;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SavingsGoalForm(
            clock: FixedClock(DateTime.utc(2026, 10, 8)),
            onSubmit: (_, target, _) => submittedTarget = target,
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('goal-save')));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên mục tiêu.'), findsOneWidget);
    expect(find.text('Vui lòng nhập số tiền đích.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('goal-name')), 'Mua xe');
    await tester.enterText(find.byKey(const Key('goal-target')), '1.5');
    await tester.tap(find.byKey(const Key('goal-save')));
    await tester.pump();
    expect(find.text('Số tiền đích phải là số nguyên VND.'), findsOneWidget);
    expect(submittedTarget, isNull);
    await tester.enterText(find.byKey(const Key('goal-target')), '1000000000');
    await tester.tap(find.byKey(const Key('goal-save')));
    await tester.pump();
    expect(submittedTarget, '1000000000');
  });

  testWidgets(
    'progress displays integer VND and raw percent; indicator alone is clamped',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SavingsGoalProgress(goal: savedGoal)),
        ),
      );
      expect(find.textContaining('Đã đạt 250.000'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.25,
      );
      const over = SavingsGoal(
        id: 'a',
        ownerId: 'user-a',
        name: 'Goal',
        targetAmount: 100,
        savedAmount: 150,
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SavingsGoalProgress(goal: over)),
        ),
      );
      expect(find.text('150%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        1,
      );
    },
  );

  Future<ProviderContainer> openGoals(
    WidgetTester tester,
    FakeAuthRepository auth,
    FakeSavingsGoalRepository repository,
  ) async {
    final categories = FakeCategoryRepository(auth);
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
        savingsGoalRepositoryProvider.overrideWithValue(repository),
        savingsContributionRepositoryProvider.overrideWithValue(
          FakeSavingsContributionRepository(repository),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await repository.changes.close();
      await categories.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go('/savings-goals');
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
    'create failure retains form input and shows no success; retry saves',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)
        ..failure = DomainErrorCode.networkFailure;
      await openGoals(tester, auth, goals);
      await tester.tap(find.byKey(const Key('goal-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('goal-name')), 'Mua xe');
      await tester.enterText(find.byKey(const Key('goal-target')), '1000000');
      await tester.ensureVisible(find.byKey(const Key('goal-save')));
      await tester.tap(find.byKey(const Key('goal-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu mục tiêu.'), findsNothing);
      expect(goals.documents, isEmpty);
      expect(find.text('Mua xe'), findsOneWidget);
      goals.failure = null;
      await tester.tap(find.byKey(const Key('goal-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Mua xe'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(goals.documents.values.single['targetAmount'], 1000000);
    },
  );

  testWidgets('pending save disables resubmission and failure stays visible', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final pending = Completer<DomainResult<void>>();
    final goals = FakeSavingsGoalRepository(auth)..pending = pending.future;
    await openGoals(tester, auth, goals);
    await tester.tap(find.byKey(const Key('goal-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('goal-name')), 'Goal');
    await tester.enterText(find.byKey(const Key('goal-target')), '1');
    await tester.ensureVisible(find.byKey(const Key('goal-save')));
    await tester.tap(find.byKey(const Key('goal-save')));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('goal-save'))).onPressed,
      isNull,
    );
    expect(goals.writes, 1);
    pending.complete(const Failure(DomainErrorCode.networkFailure));
    await tester.pumpAndSettle();
    expect(find.text('Đã lưu mục tiêu.'), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets(
    'detail edits preserve contributions, cancel delete, then failure and success',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)
        ..seed(
          savedGoal,
          contributions: {
            'c1': {'amount': 250000},
          },
        );
      final container = await openGoals(tester, auth, goals);
      await tester.tap(find.text('Xem chi tiết'));
      await tester.pumpAndSettle();
      expect(find.text('25%'), findsOneWidget);
      await tester.tap(find.text('Sửa mục tiêu'));
      await tester.pumpAndSettle();
      expect(find.text('1000000'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('goal-name')), 'New Goal');
      await tester.enterText(find.byKey(const Key('goal-target')), '1');
      await tester.enterText(
        find.byKey(const Key('goal-deadline')),
        '2000-01-01',
      );
      await tester.ensureVisible(find.byKey(const Key('goal-save')));
      await tester.tap(find.byKey(const Key('goal-save')));
      await tester.pumpAndSettle();
      expect(find.text('New Goal'), findsOneWidget);
      expect(find.textContaining('Đã đạt 250.000'), findsOneWidget);
      expect(goals.documents['user-a/a']!['contributions'], {
        'c1': {'amount': 250000},
      });
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Xóa mục tiêu'));
      await tester.tap(find.text('Xóa mục tiêu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(goals.documents, isNotEmpty);
      goals.failure = DomainErrorCode.networkFailure;
      await tester.tap(find.text('Xóa mục tiêu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa').last);
      await tester.pumpAndSettle();
      expect(goals.documents, isNotEmpty);
      expect(find.text('Đã xóa mục tiêu.'), findsNothing);
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      goals.failure = null;
      await tester.ensureVisible(find.text('Xóa mục tiêu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa mục tiêu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa').last);
      await tester.pumpAndSettle();
      expect(goals.documents, isEmpty);
      expect(
        container.read(routerProvider).routeInformationProvider.value.uri.path,
        '/savings-goals',
      );
      expect(find.text('Chưa có mục tiêu tiết kiệm.'), findsOneWidget);
    },
  );

  testWidgets(
    'identity changes clear old goals, detail is protected after logout',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)
        ..seed(savedGoal)
        ..seed(
          const SavingsGoal(
            id: 'b',
            ownerId: 'user-b',
            name: 'Private B',
            targetAmount: 1,
            savedAmount: 0,
          ),
        );
      final container = await openGoals(tester, auth, goals);
      expect(find.text('Mua xe'), findsOneWidget);
      auth.setUser(userB);
      await tester.pumpAndSettle();
      expect(find.text('Mua xe'), findsNothing);
      expect(find.text('Private B'), findsOneWidget);
      container.read(routerProvider).go('/savings-goals/a');
      await tester.pumpAndSettle();
      expect(find.text('Mua xe'), findsNothing);
      expect(find.text('Dữ liệu không còn tồn tại.'), findsOneWidget);
      auth.setUser(null);
      await tester.pumpAndSettle();
      expect(
        container.read(routerProvider).routeInformationProvider.value.uri.path,
        '/login',
      );
      expect(find.byKey(const Key('auth-email')), findsOneWidget);
    },
  );

  testWidgets(
    'changing session closes the editor containing previous user data',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final goals = FakeSavingsGoalRepository(auth)..seed(savedGoal);
      await openGoals(tester, auth, goals);
      await tester.tap(find.byTooltip('Sửa mục tiêu'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      auth.setUser(userB);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Mua xe'), findsNothing);
      expect(goals.writes, 0);
    },
  );
}
