import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../domain/profile_repository.dart';

final class FirebaseProfileRepository implements ProfileRepository {
  const FirebaseProfileRepository(this.auth);
  final FirebaseAuth auth;

  @override
  Future<DomainResult<void>> updateDisplayName(String displayName) async {
    final user = auth.currentUser;
    if (user == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      await user.updateDisplayName(displayName);
      if (auth.currentUser?.uid != user.uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      return const Success(null);
    } on FirebaseAuthException catch (error) {
      return Failure(mapFirebaseError(error.code));
    } catch (_) {
      return const Failure(DomainErrorCode.unknown);
    }
  }
}
