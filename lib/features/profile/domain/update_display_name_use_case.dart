import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import 'profile_repository.dart';

final class UpdateDisplayNameUseCase {
  const UpdateDisplayNameUseCase(this.repository, this.session);
  final ProfileRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call(String displayName) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    // Empty display names are allowed; no length policy was specified.
    return repository.updateDisplayName(displayName.trim());
  }
}
