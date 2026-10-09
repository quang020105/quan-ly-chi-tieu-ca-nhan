import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/presentation/recurring_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/presentation/savings_goal_providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/presentation/transaction_providers.dart';
import '../support/business_integration_fixture.dart';
import '../support/fakes.dart';

void main() {
  late BusinessIntegrationFixture f;
  Future<ProviderContainer> open(WidgetTester tester) async {
    f = BusinessIntegrationFixture();
    final container = ProviderContainer(
      overrides: [
        appHomePathProvider.overrideWithValue('/categories'),
        authRepositoryProvider.overrideWithValue(f.auth),
        categoryRepositoryProvider.overrideWithValue(f.categories),
        transactionRepositoryProvider.overrideWithValue(f.financial),
        transactionClockProvider.overrideWithValue(f.clock),
        savingsGoalRepositoryProvider.overrideWithValue(f.goals),
        savingsContributionRepositoryProvider.overrideWithValue(
          f.contributions,
        ),
        recurringScheduleRepositoryProvider.overrideWithValue(f.recurring),
        recurringOccurrenceRepositoryProvider.overrideWithValue(f.recurring),
      ],
    );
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
    return container;
  }

  Future<void> categoryForm(WidgetTester tester) async {
    await tester.tap(find.text('Thêm danh mục'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('category-name')),
      'Danh mục mới',
    );
    await tester.tap(find.byKey(const Key('category-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chi').last);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'category dialog retry retains request ID after a lost acknowledgement',
    (tester) async {
      await open(tester);
      await categoryForm(tester);
      f.categories.failAfterCommitOnce = true;
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu danh mục.'), findsNothing);
      expect(
        f.categories.owned.where((c) => c.name == 'Danh mục mới'),
        hasLength(1),
      );
      final id = f.categories.owned
          .firstWhere((c) => c.name == 'Danh mục mới')
          .id;
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        f.categories.owned.where((c) => c.name == 'Danh mục mới').single.id,
        id,
      );
      expect(find.text('Đã lưu danh mục.'), findsOneWidget);
    },
  );

  testWidgets(
    'goal dialog retry creates one goal and reports success only on acknowledgement',
    (tester) async {
      final container = await open(tester);
      container.read(routerProvider).go('/savings-goals');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo mục tiêu'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('goal-name')),
        'Mục tiêu mới',
      );
      await tester.enterText(find.byKey(const Key('goal-target')), '1000');
      f.goals.failAfterCommitOnce = true;
      await tester.ensureVisible(find.byKey(const Key('goal-save')));
      await tester.tap(find.byKey(const Key('goal-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu mục tiêu.'), findsNothing);
      final saved = f.goals.documents.entries
          .where((e) => e.value['name'] == 'Mục tiêu mới')
          .single
          .key;
      await tester.tap(find.byKey(const Key('goal-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        f.goals.documents.entries
            .where((e) => e.value['name'] == 'Mục tiêu mới')
            .single
            .key,
        saved,
      );
      expect(find.text('Đã lưu mục tiêu.'), findsOneWidget);
    },
  );

  testWidgets(
    'switching account closes category edit/delete dialogs and hides the previous name',
    (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Sửa danh mục').first);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      f.auth.setUser(userB);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('user-a'), findsNothing);
      await tester.tap(find.byTooltip('Xóa danh mục').first);
      await tester.pumpAndSettle();
      f.auth.setUser(userA);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('user-b'), findsNothing);
      expect(f.categories.records, hasLength(6));
    },
  );

  testWidgets(
    'a stale form cannot save into the new account before auth rebuild arrives',
    (tester) async {
      await open(tester);
      await categoryForm(tester);
      f.auth.setUser(userB);
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(f.categories.records, hasLength(6));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Đã lưu danh mục.'), findsNothing);
    },
  );
}
