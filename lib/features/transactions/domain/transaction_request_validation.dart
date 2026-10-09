import '../../../core/errors/domain_result.dart';
import '../../../core/utils/request_id.dart';
import 'financial_transaction.dart';

DomainResult<String> validateTransactionRequestId(String requestId) =>
    validateDocumentRequestId(requestId);

/// Compare business input only; a category name snapshot may change on a retry.
bool sameTransactionRequest(TransactionDraft left, TransactionDraft right) {
  if (left.type != right.type) return false;
  if (left.amount != right.amount) return false;
  if (left.categoryId != right.categoryId) return false;
  if (left.transactionDate != right.transactionDate) return false;
  if (left.note != right.note) return false;
  return true;
}
