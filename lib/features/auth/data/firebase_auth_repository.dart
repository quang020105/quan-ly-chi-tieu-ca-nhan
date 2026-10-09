import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../domain/auth_repository.dart';

final class FirebaseAuthRepository implements AuthRepository {
  const FirebaseAuthRepository(this.auth);
  final FirebaseAuth auth;

  AppUser? _mapUser(User? user) {
    if (user == null) return null;
    return AppUser(
      id: user.uid,
      email: user.email ?? '',
      displayName: user.displayName,
    );
  }

  @override
  AppUser? get currentUser => _mapUser(auth.currentUser);

  @override
  Stream<AppUser?> watchUser() => auth.userChanges().map(_mapUser);

  Future<DomainResult<void>> _run(Future<void> Function() action) async {
    try {
      await action();
      return const Success(null);
    } on FirebaseAuthException catch (error) {
      return Failure(mapFirebaseError(error.code));
    } catch (_) {
      return const Failure(DomainErrorCode.unknown);
    }
  }

  @override
  Future<DomainResult<void>> register(String email, String password) =>
      _run(() async {
        await auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      });

  @override
  Future<DomainResult<void>> signIn(String email, String password) =>
      _run(() async {
        await auth.signInWithEmailAndPassword(email: email, password: password);
      });

  @override
  Future<DomainResult<void>> sendPasswordReset(String email) => _run(() async {
    try {
      await auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      // Match Firebase's enumeration-protected reset response.
      if (error.code != 'user-not-found') rethrow;
    }
  });

  @override
  Future<DomainResult<void>> signOut() => _run(auth.signOut);
}
