import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import '../../categories/domain/category.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/domain/transaction_category_validator.dart';
import 'recurring_schedule.dart';

bool isScheduleActive(RecurringStatus status) {
  if (status == RecurringStatus.active) return true;
  return false;
}

bool isDue(CalendarDate today, CalendarDate dueDate) {
  final comparison = today.compareTo(dueDate);
  if (comparison < 0) {
    return false;
  }
  return true;
}

bool isOccurrenceAlreadyProcessed(bool processed) {
  if (processed) return true;
  return false;
}

bool isWithinSchedule(CalendarDate dueDate, CalendarDate? endDate) {
  if (endDate == null) {
    return true;
  }
  final comparison = dueDate.compareTo(endDate);
  if (comparison > 0) {
    return false;
  }
  return true;
}

DomainResult<Category> validateRecurringCategory(
  Category? category,
  String ownerId,
  TransactionType type,
) => validateCategoryForTransaction(category, ownerId, type);

/// Validate a repository result without reading storage; preserves error order.
DomainResult<Category> validateRecurringCategoryLookup({
  required DomainResult<Category> result,
  required String expectedCategoryId,
  required String ownerId,
  required TransactionType type,
  RecurringOccurrenceValidator validator = const RecurringOccurrenceValidator(),
}) {
  if (result is Failure<Category>) {
    if (result.code == DomainErrorCode.notFound) {
      return const Failure(DomainErrorCode.transactionCategoryNotFound);
    }
    return Failure(result.code);
  }
  final category = (result as Success<Category>).value;
  if (category.id != expectedCategoryId) {
    return const Failure(DomainErrorCode.invalidData);
  }
  return validator.category(category, ownerId, type);
}

final class RecurringOccurrenceValidator {
  const RecurringOccurrenceValidator();
  bool active(RecurringStatus status) => isScheduleActive(status);
  bool due(CalendarDate today, CalendarDate date) => isDue(today, date);
  bool processed(bool value) => isOccurrenceAlreadyProcessed(value);
  bool within(CalendarDate date, CalendarDate? end) =>
      isWithinSchedule(date, end);
  DomainResult<Category> category(
    Category? value,
    String uid,
    TransactionType type,
  ) => validateRecurringCategory(value, uid, type);
}
