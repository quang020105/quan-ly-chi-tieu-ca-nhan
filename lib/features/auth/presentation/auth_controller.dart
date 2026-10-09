import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';

final authControllerProvider =
    NotifierProvider.autoDispose<AuthController, OperationState>(
      AuthController.new,
    );

final class AuthController extends OperationController {
  Future<DomainResult<void>> signIn(String email, String password) =>
      run(() => ref.read(signInUseCaseProvider)(email, password));
  Future<DomainResult<void>> register(String email, String password) =>
      run(() => ref.read(registerUseCaseProvider)(email, password));
  Future<DomainResult<void>> resetPassword(String email) =>
      run(() => ref.read(resetPasswordUseCaseProvider)(email));
  Future<DomainResult<void>> signOut() =>
      run(() => ref.read(signOutUseCaseProvider)());
}
