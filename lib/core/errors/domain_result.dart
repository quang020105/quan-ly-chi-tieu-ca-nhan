enum DomainErrorCode {
  amountBelowMinimum,
  amountAboveMaximum,
  amountRequired,
  amountNotInteger,
  contributionAmountRequired,
  contributionAmountNotInteger,
  transactionTypeRequired,
  invalidTransactionType,
  invalidRecurringFrequency,
  recurringScheduleChanged,
  invalidBudgetPeriod,
  invalidDashboardPeriod,
  reportDateRangeRequired,
  invalidReportFormat,
  reportGenerationFailure,
  reportCreateFailure,
  reportShareFailure,
  reportOpenFailure,
  budgetScopeRequired,
  invalidBudgetScope,
  budgetLimitRequired,
  budgetLimitNotInteger,
  budgetCategoryRequired,
  budgetCategoryNotFound,
  budgetCategoryMustBeExpense,
  transactionAmountRequired,
  transactionAmountNotInteger,
  transactionDateRequired,
  transactionDateInFuture,
  transactionNoteTooLong,
  transactionCategoryRequired,
  transactionCategoryNotFound,
  transactionCategoryTypeMismatch,
  invalidRequestId,
  idempotencyConflict,
  goalNameRequired,
  invalidDate,
  reversedDateRange,
  categoryNameRequired,
  invalidCategoryType,
  emailRequired,
  passwordRequired,
  invalidEmail,
  weakPassword,
  emailAlreadyInUse,
  invalidCredentials,
  userDisabled,
  tooManyRequests,
  operationNotAllowed,
  operationInProgress,
  unauthenticated,
  permissionDenied,
  notFound,
  invalidData,
  networkFailure,
  unknown,
}

sealed class DomainResult<T> {
  const DomainResult();
}

final class Success<T> extends DomainResult<T> {
  const Success(this.value);

  final T value;
}

final class Failure<T> extends DomainResult<T> {
  const Failure(this.code);

  final DomainErrorCode code;
}
