import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import 'financial_transaction.dart';
import 'transaction_category_validator.dart';
import 'transaction_date_validator.dart';
import 'transaction_note_validator.dart';
import 'transaction_type_validator.dart';
import 'transaction_validation.dart';

/// Pure validation pipeline, with each business decision in its own validator.
final class TransactionFieldsValidator {
  const TransactionFieldsValidator({
    this.amount = const TransactionAmountValidator(),
    this.date = const TransactionDateValidator(),
    this.note = const TransactionNoteValidator(),
  });
  final TransactionAmountValidator amount;
  final TransactionDateValidator date;
  final TransactionNoteValidator note;

  DomainResult<TransactionDraft> validate(
    TransactionInput input,
    CalendarDate today,
  ) {
    final typeResult = validateTransactionType(input.type);
    if (typeResult is Failure<TransactionType>) return Failure(typeResult.code);
    final amountResult = amount.validate(input.amount);
    if (amountResult is Failure<int>) return Failure(amountResult.code);
    final categoryResult = validateTransactionCategorySelection(
      input.categoryId,
    );
    if (categoryResult is Failure<String>) return Failure(categoryResult.code);
    final dateResult = date.validate(input.transactionDate, today);
    if (dateResult is Failure<CalendarDate>) return Failure(dateResult.code);
    final noteResult = note.validate(input.note);
    if (noteResult is Failure<String>) return Failure(noteResult.code);
    return Success(
      TransactionDraft(
        type: (typeResult as Success<TransactionType>).value,
        amount: (amountResult as Success<int>).value,
        categoryId: (categoryResult as Success<String>).value,
        transactionDate: (dateResult as Success<CalendarDate>).value,
        note: (noteResult as Success<String>).value,
      ),
    );
  }
}
