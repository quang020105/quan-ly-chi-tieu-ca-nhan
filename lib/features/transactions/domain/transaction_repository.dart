import '../../../core/errors/domain_result.dart';
import 'financial_transaction.dart';

abstract interface class TransactionRepository {
  Future<DomainResult<void>> create(String requestId, TransactionDraft draft);
  Future<DomainResult<void>> update(String id, TransactionDraft draft);
  Future<DomainResult<void>> delete(String id);
  Future<DomainResult<FinancialTransaction>> get(String id);

  /// Server refresh source shared with future budget/dashboard consumers.
  Future<DomainResult<List<FinancialTransaction>>> getAll();
  Stream<DomainResult<List<FinancialTransaction>>> watchAll();
  Stream<DomainResult<FinancialTransaction>> watchTransaction(String id);
}
