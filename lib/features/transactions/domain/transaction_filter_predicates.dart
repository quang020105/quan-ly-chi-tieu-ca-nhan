import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';
import 'financial_transaction.dart';

DomainResult<void> validateDateRange(CalendarDate? from, CalendarDate? to) {
  if (from == null) return const Success(null);
  if (to == null) return const Success(null);
  if (from.compareTo(to) > 0) {
    return const Failure(DomainErrorCode.reversedDateRange);
  } else {
    return const Success(null);
  }
}

bool matchesKeyword(String note, String keyword) {
  if (keyword.isEmpty) return true;
  return note.toLowerCase().contains(keyword.toLowerCase());
}

bool matchesDate(CalendarDate date, CalendarDate? from, CalendarDate? to) {
  if (from != null) {
    if (date.compareTo(from) < 0) return false;
  }
  if (to != null) {
    if (date.compareTo(to) > 0) return false;
  }
  return true;
}

bool matchesType(TransactionType type, TransactionType? selected) {
  if (selected == null) return true;
  return type == selected;
}

bool matchesCategory(String categoryId, String? selected) {
  if (selected == null) return true;
  return categoryId == selected;
}
