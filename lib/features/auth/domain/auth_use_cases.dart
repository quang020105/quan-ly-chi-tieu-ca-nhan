import '../../../core/errors/domain_result.dart';
import 'auth_repository.dart';

DomainResult<String> validateEmailInput(String email) {
  final normalized = email.trim();
  if (normalized.isEmpty) return const Failure(DomainErrorCode.emailRequired);
  // Firebase validates email syntax; do not invent a second policy here.
  return Success(normalized);
}

DomainResult<String> validatePasswordInput(String password) {
  if (password.isEmpty) return const Failure(DomainErrorCode.passwordRequired);
  return Success(password);
}

final class RegisterUseCase {
  const RegisterUseCase(this.repository);
  final AuthRepository repository;

  Future<DomainResult<void>> call(String email, String password) async {
    final checkedEmail = validateEmailInput(email);
    if (checkedEmail is Failure<String>) return Failure(checkedEmail.code);
    final checkedPassword = validatePasswordInput(password);
    if (checkedPassword is Failure<String>) {
      return Failure(checkedPassword.code);
    }
    return repository.register(
      (checkedEmail as Success<String>).value,
      password,
    );
  }
}

final class SignInUseCase {
  const SignInUseCase(this.repository);
  final AuthRepository repository;

  Future<DomainResult<void>> call(String email, String password) async {
    final checkedEmail = validateEmailInput(email);
    if (checkedEmail is Failure<String>) return Failure(checkedEmail.code);
    final checkedPassword = validatePasswordInput(password);
    if (checkedPassword is Failure<String>) {
      return Failure(checkedPassword.code);
    }
    return repository.signIn((checkedEmail as Success<String>).value, password);
  }
}

final class ResetPasswordUseCase {
  const ResetPasswordUseCase(this.repository);
  final AuthRepository repository;

  Future<DomainResult<void>> call(String email) async {
    final checked = validateEmailInput(email);
    if (checked is Failure<String>) return Failure(checked.code);
    return repository.sendPasswordReset((checked as Success<String>).value);
  }
}

final class SignOutUseCase {
  const SignOutUseCase(this.repository);
  final AuthRepository repository;

  Future<DomainResult<void>> call() => repository.signOut();
}
