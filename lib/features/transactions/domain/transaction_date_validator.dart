import '../../../core/errors/domain_result.dart';
import '../../../core/time/calendar_date.dart';

DomainResult<CalendarDate> parseTransactionDate(String? raw) {
  if (raw == null) {
    return const Failure(DomainErrorCode.transactionDateRequired);
  }
  final value = raw.trim();
  if (value.isEmpty) {
    return const Failure(DomainErrorCode.transactionDateRequired);
  }
  final match = RegExp(r'^([+-]?\d+)-(\d{1,2})-(\d{1,2})$').firstMatch(value);
  if (match == null) return const Failure(DomainErrorCode.invalidDate);
  final year = int.tryParse(match.group(1)!);
  if (year == null) return const Failure(DomainErrorCode.invalidDate);
  return CalendarDate.create(
    year,
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

DomainResult<CalendarDate> validateTransactionDate(
  CalendarDate? date,
  CalendarDate today,
) {
  if (date == null) {
    return const Failure(DomainErrorCode.transactionDateRequired);
  }
  final comparison = date.compareTo(today);
  if (comparison > 0) {
    return const Failure(DomainErrorCode.transactionDateInFuture);
  }
  return Success(date);
}

final class TransactionDateValidator {
  const TransactionDateValidator();
  DomainResult<CalendarDate> validate(String? raw, CalendarDate today) {
    final parsed = parseTransactionDate(raw);
    if (parsed is Failure<CalendarDate>) return parsed;
    return validateTransactionDate(
      (parsed as Success<CalendarDate>).value,
      today,
    );
  }
}
