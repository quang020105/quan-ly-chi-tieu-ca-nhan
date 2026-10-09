import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';

final profileControllerProvider =
    NotifierProvider.autoDispose<ProfileController, OperationState>(
      ProfileController.new,
    );

final class ProfileController extends OperationController {
  Future<DomainResult<void>> updateDisplayName(String name) =>
      run(() => ref.read(updateDisplayNameUseCaseProvider)(name));
}
