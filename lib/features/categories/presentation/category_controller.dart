import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/state/operation_controller.dart';

final categoryControllerProvider =
    NotifierProvider.autoDispose<CategoryController, OperationState>(
      CategoryController.new,
    );

final class CategoryController extends OperationController {
  Future<DomainResult<void>> create(
    String name,
    String? type, {
    String? requestId,
  }) => run(
    () => ref.read(createCategoryUseCaseProvider)(
      name,
      type,
      requestId: requestId,
    ),
  );
  Future<DomainResult<void>> update(String id, String name, String? type) =>
      run(() => ref.read(updateCategoryUseCaseProvider)(id, name, type));
  Future<DomainResult<void>> delete(String id) =>
      run(() => ref.read(deleteCategoryUseCaseProvider)(id));
}
