import '../support/fake_recurring_runner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/app.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/router.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import '../support/fakes.dart';

void main() {
  testWidgets('guard follows login/logout and protects direct profile route', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    final categories = FakeCategoryRepository(auth);
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await categories.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-email')), findsOneWidget);
    container.read(routerProvider).go('/profile');
    await tester.pumpAndSettle();
    expect(
      container.read(routerProvider).routeInformationProvider.value.uri.path,
      '/login',
    );
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'a@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'password');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Danh mục của bạn'), findsOneWidget);
    await tester.tap(find.byTooltip('Đăng xuất'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth-email')), findsOneWidget);
    expect(find.text('Danh mục của bạn'), findsNothing);
  });

  testWidgets('switching users clears the previous list and profile', (
    tester,
  ) async {
    final auth = FakeAuthRepository(userA);
    final categories = FakeCategoryRepository(auth)
      ..records.addAll([
        const Category(
          id: 'a',
          ownerId: 'user-a',
          name: 'Private A',
          type: CategoryType.income,
        ),
        const Category(
          id: 'b',
          ownerId: 'user-b',
          name: 'Private B',
          type: CategoryType.expense,
        ),
      ]);
    final container = ProviderContainer(
      overrides: [
        ...categoryScreenTestOverrides,
        authRepositoryProvider.overrideWithValue(auth),
        categoryRepositoryProvider.overrideWithValue(categories),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await auth.changes.close();
      await categories.changes.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const PersonalExpenseApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Private A'), findsOneWidget);
    expect(find.text('Private B'), findsNothing);
    auth.setUser(userB);
    await tester.pumpAndSettle();
    expect(find.text('Private A'), findsNothing);
    expect(find.text('Private B'), findsOneWidget);
    container.read(routerProvider).go('/profile');
    await tester.pumpAndSettle();
    expect(find.text(userB.email), findsOneWidget);
    expect(find.text(userA.email), findsNothing);
  });

  testWidgets(
    'category CRUD displays only acknowledged success; save error keeps dialog',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final categories = FakeCategoryRepository(auth)
        ..failure = DomainErrorCode.networkFailure;
      addTearDown(() async {
        await auth.changes.close();
        await categories.changes.close();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...categoryScreenTestOverrides,
            authRepositoryProvider.overrideWithValue(auth),
            categoryRepositoryProvider.overrideWithValue(categories),
          ],
          child: const PersonalExpenseApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm danh mục'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('category-name')), 'Food');
      await tester.tap(find.byKey(const Key('category-type')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chi').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Đã lưu danh mục.'), findsNothing);
      expect(categories.records, isEmpty);
      categories.failure = null;
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(categories.records.single.name, 'Food');
      // The first list subscription failed: retry establishes a fresh subscription.
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Sửa danh mục'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('category-name')), 'Meals');
      await tester.tap(find.byKey(const Key('category-save')));
      await tester.pumpAndSettle();
      expect(find.text('Meals'), findsOneWidget);
      await tester.tap(find.byTooltip('Xóa danh mục'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa').last);
      await tester.pumpAndSettle();
      expect(categories.records, isEmpty);
      expect(find.text('Meals'), findsNothing);
    },
  );
}
