import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/firebase_error_mapper.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/auth/domain/auth_use_cases.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/profile/domain/update_display_name_use_case.dart';
import '../support/fakes.dart';

void main() {
  late FakeAuthRepository auth;
  setUp(() => auth = FakeAuthRepository());
  tearDown(() => auth.changes.close());

  test('email/password required checks do not call repository', () async {
    final register = RegisterUseCase(auth);
    final signIn = SignInUseCase(auth);
    for (final action in [register.call, signIn.call]) {
      expect(
        (await action('  ', 'pw') as Failure).code,
        DomainErrorCode.emailRequired,
      );
      expect(
        (await action('a@example.com', '') as Failure).code,
        DomainErrorCode.passwordRequired,
      );
    }
    expect(
      (await ResetPasswordUseCase(auth)(' ') as Failure).code,
      DomainErrorCode.emailRequired,
    );
    expect(auth.calls, 0);
  });
  test(
    'registration and login normalize email and preserve exact password',
    () async {
      expect(
        await RegisterUseCase(auth)(' a@example.com ', ' pw '),
        isA<Success<void>>(),
      );
      expect(auth.lastAction, 'register');
      expect(auth.lastEmail, 'a@example.com');
      expect(auth.lastPassword, ' pw ');
      expect(
        await SignInUseCase(auth)(' b@example.com ', 'different'),
        isA<Success<void>>(),
      );
      expect(auth.lastAction, 'signIn');
      expect(auth.currentUser?.email, 'b@example.com');
    },
  );
  test(
    'auth failures stay failures; reset and sign out delegate correctly',
    () async {
      auth.failure = DomainErrorCode.invalidCredentials;
      expect(
        (await SignInUseCase(auth)('a@example.com', 'bad') as Failure).code,
        DomainErrorCode.invalidCredentials,
      );
      auth.failure = DomainErrorCode.emailAlreadyInUse;
      expect(
        (await RegisterUseCase(auth)('a@example.com', 'pw') as Failure).code,
        DomainErrorCode.emailAlreadyInUse,
      );
      auth.failure = DomainErrorCode.networkFailure;
      expect(
        (await ResetPasswordUseCase(auth)('a@example.com') as Failure).code,
        DomainErrorCode.networkFailure,
      );
      auth.currentUser = userA;
      expect(await SignOutUseCase(auth)(), isA<Failure<void>>());
      expect(auth.currentUser, userA);
      auth.failure = null;
      expect(
        await ResetPasswordUseCase(auth)(' a@example.com '),
        isA<Success<void>>(),
      );
      expect(auth.lastEmail, 'a@example.com');
      expect(await SignOutUseCase(auth)(), isA<Success<void>>());
      expect(auth.currentUser, isNull);
    },
  );
  test(
    'profile updates current name, preserves email, allows empty name',
    () async {
      final repository = FakeProfileRepository(auth);
      final update = UpdateDisplayNameUseCase(repository, auth);
      expect(
        (await update('Name') as Failure).code,
        DomainErrorCode.unauthenticated,
      );
      expect(repository.calls, 0);
      auth.currentUser = userA;
      expect(await update('  New name  '), isA<Success<void>>());
      expect(auth.currentUser?.displayName, 'New name');
      expect(auth.currentUser?.email, userA.email);
      expect(auth.currentUser?.id, userA.id);
      expect(await update('  '), isA<Success<void>>());
      expect(auth.currentUser?.displayName, '');
      repository.failure = DomainErrorCode.networkFailure;
      expect(await update('Should not save'), isA<Failure<void>>());
      expect(auth.currentUser?.displayName, '');
    },
  );
  test('Firebase errors become typed codes', () {
    expect(
      mapFirebaseError('permission-denied'),
      DomainErrorCode.permissionDenied,
    );
    expect(
      mapFirebaseError('invalid-credential'),
      DomainErrorCode.invalidCredentials,
    );
    expect(mapFirebaseError('weak-password'), DomainErrorCode.weakPassword);
    expect(mapFirebaseError('unavailable'), DomainErrorCode.networkFailure);
    expect(mapFirebaseError('unexpected'), DomainErrorCode.unknown);
  });
}
