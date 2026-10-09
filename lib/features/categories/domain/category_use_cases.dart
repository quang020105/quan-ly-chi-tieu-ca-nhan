import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/utils/request_id.dart';
import 'category.dart';
import 'category_repository.dart';
import 'category_validation.dart';

final class CreateCategoryUseCase {
  const CreateCategoryUseCase(this.repository, this.session);
  final CategoryRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call(
    String name,
    String? type, {
    String? requestId,
  }) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (requestId != null) {
      final key = validateDocumentRequestId(requestId);
      if (key is Failure<String>) return Failure(key.code);
    }
    final checkedName = validateCategoryName(name);
    if (checkedName is Failure<String>) return Failure(checkedName.code);
    final checkedType = validateCategoryType(type);
    if (checkedType is Failure<CategoryType>) return Failure(checkedType.code);
    return repository.create(
      (checkedName as Success<String>).value,
      (checkedType as Success<CategoryType>).value,
      requestId: requestId,
    );
  }
}

final class UpdateCategoryUseCase {
  const UpdateCategoryUseCase(this.repository, this.session);
  final CategoryRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call(String id, String name, String? type) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    final checkedName = validateCategoryName(name);
    if (checkedName is Failure<String>) return Failure(checkedName.code);
    final checkedType = validateCategoryType(type);
    if (checkedType is Failure<CategoryType>) return Failure(checkedType.code);
    return repository.update(
      id,
      (checkedName as Success<String>).value,
      (checkedType as Success<CategoryType>).value,
    );
  }
}

final class DeleteCategoryUseCase {
  const DeleteCategoryUseCase(this.repository, this.session);
  final CategoryRepository repository;
  final AuthSession session;

  Future<DomainResult<void>> call(String id) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.delete(id);
  }
}

final class GetCategoriesUseCase {
  const GetCategoriesUseCase(this.repository, this.session);
  final CategoryRepository repository;
  final AuthSession session;

  Stream<DomainResult<List<Category>>> call() {
    final ownerId = session.currentUser?.id;
    if (ownerId == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.watch().map((result) {
      if (session.currentUser?.id != ownerId) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      if (result is Success<List<Category>>) {
        for (final category in result.value) {
          if (category.ownerId != ownerId) {
            return const Failure(DomainErrorCode.permissionDenied);
          }
        }
      }
      return result;
    });
  }
}
