import '../../../core/errors/domain_result.dart';
import 'category.dart';

/// Implementations must scope every operation to the authenticated session.
/// Callers cannot supply an owner ID, including on updates and deletes.
abstract interface class CategoryRepository {
  Future<DomainResult<void>> create(
    String name,
    CategoryType type, {
    String? requestId,
  });
  Future<DomainResult<void>> update(String id, String name, CategoryType type);
  Future<DomainResult<void>> delete(String id);
  Future<DomainResult<Category>> get(String id);
  Stream<DomainResult<List<Category>>> watch();
}
