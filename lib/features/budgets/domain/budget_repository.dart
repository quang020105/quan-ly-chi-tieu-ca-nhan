import '../../../core/errors/domain_result.dart';
import 'budget.dart';

abstract interface class BudgetRepository {
  Future<DomainResult<void>> create(String id, BudgetDraft draft);
  Future<DomainResult<void>> update(String id, BudgetDraft draft);
  Future<DomainResult<void>> delete(String id);
  Future<DomainResult<List<Budget>>> getAll();
  Stream<DomainResult<List<Budget>>> watchAll();
}
