import 'domain_result.dart';

DomainErrorCode mapFirebaseError(String code) {
  switch (code) {
    case 'invalid-email':
      return DomainErrorCode.invalidEmail;
    case 'weak-password':
      return DomainErrorCode.weakPassword;
    case 'email-already-in-use':
      return DomainErrorCode.emailAlreadyInUse;
    case 'invalid-credential':
    case 'invalid-login-credentials':
    case 'user-not-found':
    case 'wrong-password':
      return DomainErrorCode.invalidCredentials;
    case 'user-disabled':
      return DomainErrorCode.userDisabled;
    case 'too-many-requests':
      return DomainErrorCode.tooManyRequests;
    case 'operation-not-allowed':
      return DomainErrorCode.operationNotAllowed;
    case 'unauthenticated':
    case 'user-token-expired':
    case 'invalid-user-token':
    case 'requires-recent-login':
      return DomainErrorCode.unauthenticated;
    case 'permission-denied':
      return DomainErrorCode.permissionDenied;
    case 'not-found':
      return DomainErrorCode.notFound;
    case 'network-request-failed':
    case 'unavailable':
    case 'deadline-exceeded':
      return DomainErrorCode.networkFailure;
    default:
      return DomainErrorCode.unknown;
  }
}
