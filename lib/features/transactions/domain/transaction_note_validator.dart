import '../../../core/errors/domain_result.dart';

/// Count Unicode code points, preserving the original note, including spaces.
int transactionNoteLength(String note) => note.runes.length;

DomainResult<String> validateTransactionNote(String? raw) {
  if (raw == null) {
    return const Success('');
  }
  final length = transactionNoteLength(raw);
  if (length > 255) {
    return const Failure(DomainErrorCode.transactionNoteTooLong);
  }
  return Success(raw);
}

final class TransactionNoteValidator {
  const TransactionNoteValidator();
  DomainResult<String> validate(String? raw) => validateTransactionNote(raw);
}
