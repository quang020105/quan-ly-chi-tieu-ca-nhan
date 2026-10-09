import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_note_validator.dart';
import '../domain/transaction_type_validator.dart';
import '../domain/transaction_validation.dart';

final class TransactionCodec {
  const TransactionCodec();

  int dateKey(CalendarDate date) =>
      date.year * 10000 + date.month * 100 + date.day;

  Map<String, dynamic> payload(TransactionDraft draft) => {
    'type': draft.type.name,
    'amount': draft.amount,
    'categoryId': draft.categoryId,
    'transactionDate': {
      'year': draft.transactionDate.year,
      'month': draft.transactionDate.month,
      'day': draft.transactionDate.day,
    },
    'dateKey': dateKey(draft.transactionDate),
    'note': draft.note,
  };

  Map<String, dynamic> document(
    String uid,
    String requestId,
    TransactionDraft draft,
  ) => {
    ...payload(draft),
    'ownerId': uid,
    'requestId': requestId,
    'categoryName': draft.categoryName,
  };

  Map<String, dynamic> receipt(
    String uid,
    String requestId,
    TransactionDraft draft,
  ) => {'ownerId': uid, 'transactionId': requestId, 'payload': payload(draft)};

  DomainResult<TransactionDraft> decodeDraft(Map<String, dynamic> data) {
    final type = data['type'];
    final amount = data['amount'];
    final categoryId = data['categoryId'];
    final date = data['transactionDate'];
    final note = data['note'];
    if (type is! String) return const Failure(DomainErrorCode.invalidData);
    if (amount is! int) return const Failure(DomainErrorCode.invalidData);
    if (categoryId is! String) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (categoryId.isEmpty) return const Failure(DomainErrorCode.invalidData);
    if (date is! Map) return const Failure(DomainErrorCode.invalidData);
    if (note is! String) return const Failure(DomainErrorCode.invalidData);
    final year = date['year'];
    final month = date['month'];
    final day = date['day'];
    if (year is! int) return const Failure(DomainErrorCode.invalidData);
    if (month is! int) return const Failure(DomainErrorCode.invalidData);
    if (day is! int) return const Failure(DomainErrorCode.invalidData);
    final parsed = CalendarDate.create(year, month, day);
    if (parsed is Failure<CalendarDate>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final calendar = (parsed as Success<CalendarDate>).value;
    if (data['dateKey'] != dateKey(calendar)) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final checkedType = validateTransactionType(type);
    if (checkedType is Failure<TransactionType>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (validateTransactionAmount(amount) is Failure<int>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    if (validateTransactionNote(note) is Failure<String>) {
      return const Failure(DomainErrorCode.invalidData);
    }
    return Success(
      TransactionDraft(
        type: (checkedType as Success<TransactionType>).value,
        amount: amount,
        categoryId: categoryId,
        categoryName: data['categoryName'] is String
            ? data['categoryName'] as String
            : '',
        transactionDate: calendar,
        note: note,
      ),
    );
  }

  DomainResult<FinancialTransaction> decode(
    String id,
    Map<String, dynamic>? data,
  ) {
    if (data == null) return const Failure(DomainErrorCode.notFound);
    final ownerId = data['ownerId'];
    final requestId = data['requestId'];
    if (ownerId is! String) return const Failure(DomainErrorCode.invalidData);
    if (requestId is! String) return const Failure(DomainErrorCode.invalidData);
    final draft = decodeDraft(data);
    if (draft is Failure<TransactionDraft>) return Failure(draft.code);
    return Success(
      FinancialTransaction(
        id: id,
        ownerId: ownerId,
        requestId: requestId,
        draft: (draft as Success<TransactionDraft>).value,
      ),
    );
  }
}
