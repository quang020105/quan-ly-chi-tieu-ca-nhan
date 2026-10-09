import '../errors/domain_result.dart';

/// A storage key, not user-supplied financial input or a business constraint.
DomainResult<String> validateDocumentRequestId(String value) {
  if (value.isEmpty) return const Failure(DomainErrorCode.invalidRequestId);
  if (value.contains('/')) {
    return const Failure(DomainErrorCode.invalidRequestId);
  }
  if (value == '.') return const Failure(DomainErrorCode.invalidRequestId);
  if (value == '..') return const Failure(DomainErrorCode.invalidRequestId);
  return Success(value);
}
