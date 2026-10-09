import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';

abstract interface class AuthRepository implements AuthSession {
  Stream<AppUser?> watchUser();
  Future<DomainResult<void>> register(String email, String password);
  Future<DomainResult<void>> signIn(String email, String password);
  Future<DomainResult<void>> sendPasswordReset(String email);
  Future<DomainResult<void>> signOut();
}
