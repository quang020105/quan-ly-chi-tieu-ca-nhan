import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/providers.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/auth/presentation/auth_page.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/presentation/category_form.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/profile/presentation/profile_page.dart';
import '../support/fakes.dart';

void main() {
  testWidgets('category form requires name and type; valid form submits', (
    tester,
  ) async {
    String? savedName;
    String? savedType;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CategoryForm(
            onSubmit: (name, type) {
              savedName = name;
              savedType = type;
            },
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('category-save')));
    await tester.pump();
    expect(find.text('Vui lòng nhập tên danh mục.'), findsOneWidget);
    expect(find.text('Chọn loại Thu hoặc Chi.'), findsOneWidget);
    expect(savedName, isNull);
    await tester.enterText(find.byKey(const Key('category-name')), 'Ăn uống');
    await tester.tap(find.byKey(const Key('category-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('category-save')));
    await tester.pump();
    expect(savedName, 'Ăn uống');
    expect(savedType, 'expense');
  });

  testWidgets(
    'edit form preloads fields, disables save and shows save failure',
    (tester) async {
      const category = Category(
        id: 'id',
        ownerId: 'a',
        name: 'Lương',
        type: CategoryType.income,
      );
      var calls = 0;
      Widget form(bool saving, DomainErrorCode? error) => MaterialApp(
        home: Scaffold(
          body: CategoryForm(
            initial: category,
            isSaving: saving,
            error: error,
            onSubmit: (_, _) => calls++,
            onCancel: () {},
          ),
        ),
      );
      await tester.pumpWidget(form(true, null));
      expect(find.text('Lương'), findsOneWidget);
      expect(find.text('Thu'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('category-save')))
            .onPressed,
        isNull,
      );
      expect(calls, 0);
      await tester.pumpWidget(form(false, DomainErrorCode.networkFailure));
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.text('Lương'), findsOneWidget);
    },
  );

  testWidgets('login requires fields and shows authentication failure', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..failure = DomainErrorCode.invalidCredentials;
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: const MaterialApp(home: AuthPage(mode: AuthFormMode.signIn)),
      ),
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập email.'), findsOneWidget);
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    expect(auth.calls, 0);
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'a@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'password');
    await tester.ensureVisible(find.byKey(const Key('auth-submit')));
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
  });

  testWidgets('registration submits only once while pending', (tester) async {
    final completion = Completer<DomainResult<void>>();
    final auth = FakeAuthRepository()..pending = completion.future;
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: const MaterialApp(home: AuthPage(mode: AuthFormMode.register)),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'new@example.com',
    );
    await tester.enterText(find.byKey(const Key('auth-password')), 'password');
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('auth-submit')))
          .onPressed,
      isNull,
    );
    expect(auth.lastAction, 'register');
    expect(auth.calls, 1);
    completion.complete(const Failure(DomainErrorCode.emailAlreadyInUse));
    await tester.pumpAndSettle();
    expect(find.text('Email này đã được đăng ký.'), findsOneWidget);
  });

  testWidgets('reset password reports success only after successful request', (
    tester,
  ) async {
    final auth = FakeAuthRepository()..failure = DomainErrorCode.networkFailure;
    addTearDown(auth.changes.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: const MaterialApp(
          home: AuthPage(mode: AuthFormMode.resetPassword),
        ),
      ),
    );
    expect(find.byKey(const Key('auth-password')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('auth-email')),
      'a@example.com',
    );
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nếu email đã được đăng ký'), findsNothing);
    expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
    auth.failure = null;
    await tester.tap(find.byKey(const Key('auth-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nếu email đã được đăng ký'), findsOneWidget);
  });

  testWidgets(
    'profile email is display-only and name save failure stays visible',
    (tester) async {
      final auth = FakeAuthRepository(userA);
      final profile = FakeProfileRepository(auth)
        ..failure = DomainErrorCode.networkFailure;
      addTearDown(auth.changes.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(auth),
            profileRepositoryProvider.overrideWithValue(profile),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ProfileForm(user: userA)),
          ),
        ),
      );
      expect(
        tester.widget(find.byKey(const Key('profile-email'))),
        isA<SelectableText>(),
      );
      await tester.enterText(find.byKey(const Key('profile-name')), 'New Name');
      await tester.tap(find.byKey(const Key('profile-save')));
      await tester.pumpAndSettle();
      expect(find.text('Không thể kết nối. Vui lòng thử lại.'), findsOneWidget);
      expect(find.text('Đã cập nhật tên hiển thị.'), findsNothing);
      expect(auth.currentUser?.displayName, 'An');
      profile.failure = null;
      await tester.tap(find.byKey(const Key('profile-save')));
      await tester.pumpAndSettle();
      expect(auth.currentUser?.displayName, 'New Name');
      expect(auth.currentUser?.email, userA.email);
      expect(find.text('Đã cập nhật tên hiển thị.'), findsOneWidget);
    },
  );
}
