import '../../../core/errors/domain_result.dart';

abstract interface class ProfileRepository {
  Future<DomainResult<void>> updateDisplayName(String displayName);
}
