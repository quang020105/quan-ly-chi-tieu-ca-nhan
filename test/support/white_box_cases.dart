// Explicit test data and source decision labels. No production function is
// mocked here; both tests and the documentation generator consume these cases.
import 'dart:convert';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/dashboard/domain/dashboard_models.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/recurring_transactions/domain/recurring_schedule.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/reports/domain/report_models.dart';

class WhiteBoxMatrixRow {
  const WhiteBoxMatrixRow(
    this.function,
    this.decision,
    this.testCase,
    this.input,
    this.expected,
    this.branch,
  );
  final String function, decision, testCase, input, expected, branch;
}

enum AmountExpected { missing, notInteger, belowMinimum, aboveMaximum, valid }

class AmountCase {
  const AmountCase(
    this.suffix,
    this.raw,
    this.input,
    this.expected,
    this.path, {
    this.amount,
  });
  final String suffix, input, path;
  final Object? raw;
  final AmountExpected expected;
  final int? amount;
}

const amountCases = [
  AmountCase(
    'returnsRequired_whenInputIsNull',
    null,
    'null',
    AmountExpected.missing,
    'A1=T',
  ),
  AmountCase(
    'returnsRequired_whenStringIsEmpty',
    '',
    'String ""',
    AmountExpected.missing,
    'A1=F,A2=F,A3=F,A4=T',
  ),
  AmountCase(
    'returnsRequired_whenStringIsWhitespace',
    ' \t ',
    'String " \\t "',
    AmountExpected.missing,
    'A1=F,A2=F,A3=F,A4=T',
  ),
  AmountCase(
    'returnsNotInteger_whenInputIsDecimal',
    1.5,
    'double 1.5',
    AmountExpected.notInteger,
    'A1=F,A2=F,A3=T',
  ),
  AmountCase(
    'returnsNotInteger_whenDoubleHasWholeValue',
    1.0,
    'double 1.0',
    AmountExpected.notInteger,
    'A1=F,A2=F,A3=T',
  ),
  AmountCase(
    'returnsNotInteger_whenInputIsBoolean',
    true,
    'bool true',
    AmountExpected.notInteger,
    'A1=F,A2=F,A3=T',
  ),
  AmountCase(
    'returnsNotInteger_whenStringIsDecimal',
    '1.5',
    'String "1.5"',
    AmountExpected.notInteger,
    'A1=F,A2=F,A3=F,A4=F,A5=T',
  ),
  AmountCase(
    'returnsNotInteger_whenStringIsMalformed',
    'abc',
    'String "abc"',
    AmountExpected.notInteger,
    'A1=F,A2=F,A3=F,A4=F,A5=T',
  ),
  AmountCase(
    'returnsBelowMinimum_whenAmountIsZero',
    0,
    'int 0',
    AmountExpected.belowMinimum,
    'A1=F,A2=T; M1=T',
  ),
  AmountCase(
    'returnsBelowMinimum_whenAmountIsNegative',
    -1,
    'int -1',
    AmountExpected.belowMinimum,
    'A1=F,A2=T; M1=T',
  ),
  AmountCase(
    'returnsValid_atMinimum',
    1,
    'int 1',
    AmountExpected.valid,
    'A1=F,A2=T; M1=F,M2=F',
    amount: 1,
  ),
  AmountCase(
    'returnsValid_atMaximum',
    1000000000,
    'int 1000000000',
    AmountExpected.valid,
    'A1=F,A2=T; M1=F,M2=F',
    amount: 1000000000,
  ),
  AmountCase(
    'returnsAboveMaximum_whenAmountExceedsMaximum',
    1000000001,
    'int 1000000001',
    AmountExpected.aboveMaximum,
    'A1=F,A2=T; M1=F,M2=T',
  ),
  AmountCase(
    'returnsBelowMinimum_whenParsedAmountIsZero',
    '0',
    'String "0"',
    AmountExpected.belowMinimum,
    'A1=F,A2=F,A3=F,A4=F,A5=F; M1=T',
  ),
  AmountCase(
    'returnsValid_whenMinimumStringHasWhitespace',
    ' 1 ',
    'String " 1 "',
    AmountExpected.valid,
    'A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F',
    amount: 1,
  ),
  AmountCase(
    'returnsValid_whenMaximumIsString',
    '1000000000',
    'String "1000000000"',
    AmountExpected.valid,
    'A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=F',
    amount: 1000000000,
  ),
  AmountCase(
    'returnsAboveMaximum_whenParsedAmountExceedsMaximum',
    '1000000001',
    'String "1000000001"',
    AmountExpected.aboveMaximum,
    'A1=F,A2=F,A3=F,A4=F,A5=F; M1=F,M2=T',
  ),
];
const amountFunctions = [
  'validateSavingsTarget',
  'validateContributionAmount',
  'validateTransactionAmount',
  'validateBudgetLimit',
];
DomainErrorCode? expectedAmountError(String function, AmountExpected expected) {
  switch (expected) {
    case AmountExpected.valid:
      return null;
    case AmountExpected.belowMinimum:
      return DomainErrorCode.amountBelowMinimum;
    case AmountExpected.aboveMaximum:
      return DomainErrorCode.amountAboveMaximum;
    case AmountExpected.missing:
      switch (function) {
        case 'validateContributionAmount':
          return DomainErrorCode.contributionAmountRequired;
        case 'validateTransactionAmount':
          return DomainErrorCode.transactionAmountRequired;
        case 'validateBudgetLimit':
          return DomainErrorCode.budgetLimitRequired;
        default:
          return DomainErrorCode.amountRequired;
      }
    case AmountExpected.notInteger:
      switch (function) {
        case 'validateContributionAmount':
          return DomainErrorCode.contributionAmountNotInteger;
        case 'validateTransactionAmount':
          return DomainErrorCode.transactionAmountNotInteger;
        case 'validateBudgetLimit':
          return DomainErrorCode.budgetLimitNotInteger;
        default:
          return DomainErrorCode.amountNotInteger;
      }
  }
}

String contributionPath(AmountExpected expected) {
  switch (expected) {
    case AmountExpected.missing:
      return 'C1=T,C2=T';
    case AmountExpected.notInteger:
      return 'C1=T,C2=F,C3=T';
    case AmountExpected.belowMinimum:
    case AmountExpected.aboveMaximum:
      return 'C1=T,C2=F,C3=F';
    case AmountExpected.valid:
      return 'C1=F';
  }
}

class DateCase {
  const DateCase(this.name, this.day, this.error, this.path);
  final String name, path;
  final int? day;
  final DomainErrorCode? error;
}

const transactionDateCases = [
  DateCase(
    'returnsRequired_whenDateIsNull',
    null,
    DomainErrorCode.transactionDateRequired,
    'TD1=T',
  ),
  DateCase(
    'returnsFutureError_whenDateIsTomorrow',
    9,
    DomainErrorCode.transactionDateInFuture,
    'TD1=F,TD2=T',
  ),
  DateCase(
    'returnsValid_whenDateIsToday',
    8,
    null,
    'TD1=F,TD2=F (comparison=0)',
  ),
  DateCase(
    'returnsValid_whenDateIsBeforeToday',
    7,
    null,
    'TD1=F,TD2=F (comparison<0)',
  ),
];

class CategoryCase {
  const CategoryCase(
    this.name,
    this.kind,
    this.owner,
    this.transactionType,
    this.error,
    this.path,
  );
  final String name, owner, transactionType, path;
  final String? kind;
  final DomainErrorCode? error;
}

const transactionCategoryCases = [
  CategoryCase(
    'returnsNotFound_whenCategoryIsNull',
    null,
    'a',
    'income',
    DomainErrorCode.transactionCategoryNotFound,
    'TC1=T',
  ),
  CategoryCase(
    'returnsDenied_beforeTypeCheck_whenOwnerDiffers',
    'expense',
    'b',
    'income',
    DomainErrorCode.permissionDenied,
    'TC1=F,TC2=T',
  ),
  CategoryCase(
    'returnsValid_whenIncomeCategoryMatchesIncome',
    'income',
    'a',
    'income',
    null,
    'TC1=F,TC2=F; switch=income,TC3=F',
  ),
  CategoryCase(
    'returnsTypeMismatch_whenExpenseCategoryUsedForIncome',
    'expense',
    'a',
    'income',
    DomainErrorCode.transactionCategoryTypeMismatch,
    'TC1=F,TC2=F; switch=income,TC3=T',
  ),
  CategoryCase(
    'returnsValid_whenExpenseCategoryMatchesExpense',
    'expense',
    'a',
    'expense',
    null,
    'TC1=F,TC2=F; switch=expense,TC4=F',
  ),
  CategoryCase(
    'returnsTypeMismatch_whenIncomeCategoryUsedForExpense',
    'income',
    'a',
    'expense',
    DomainErrorCode.transactionCategoryTypeMismatch,
    'TC1=F,TC2=F; switch=expense,TC4=T',
  ),
];

class BudgetStatusCase {
  const BudgetStatusCase(this.name, this.spent, this.status, this.path);
  final String name, status, path;
  final int spent;
}

const budgetStatusCases = [
  BudgetStatusCase('returnsNormal_whenSpentIsZero', 0, 'normal', 'B1=T'),
  BudgetStatusCase('returnsNormal_below80Percent', 799999, 'normal', 'B1=T'),
  BudgetStatusCase(
    'returnsNearLimit_at80Percent',
    800000,
    'nearLimit',
    'B1=F,B2=T',
  ),
  BudgetStatusCase(
    'returnsNearLimit_below100Percent',
    999999,
    'nearLimit',
    'B1=F,B2=T',
  ),
  BudgetStatusCase(
    'returnsExhausted_at100Percent',
    1000000,
    'exhausted',
    'B1=F,B2=F,B3=T',
  ),
  BudgetStatusCase(
    'returnsExceeded_above100Percent',
    1000001,
    'exceeded',
    'B1=F,B2=F,B3=F',
  ),
];

class MonthComparisonCase {
  const MonthComparisonCase(
    this.name,
    this.current,
    this.previous,
    this.difference,
    this.state,
    this.percentage,
    this.path,
  );
  final String name, path;
  final int current, previous, difference;
  final MonthComparisonState state;
  final double? percentage;
}

const monthComparisonCases = [
  MonthComparisonCase(
    'returnsNoExpenses_whenBothMonthsAreZero',
    0,
    0,
    0,
    MonthComparisonState.noExpenses,
    null,
    'D1=T,D2=T',
  ),
  MonthComparisonCase(
    'returnsNoBaseline_whenPreviousIsZeroAndCurrentIsPositive',
    600,
    0,
    600,
    MonthComparisonState.noBaseline,
    null,
    'D1=T,D2=F',
  ),
  MonthComparisonCase(
    'returnsIncreased_whenCurrentExceedsPrevious',
    600,
    400,
    200,
    MonthComparisonState.increased,
    50,
    'D1=F,D3=T',
  ),
  MonthComparisonCase(
    'returnsDecreased_whenCurrentIsBelowPrevious',
    200,
    400,
    -200,
    MonthComparisonState.decreased,
    -50,
    'D1=F,D3=F,D4=T',
  ),
  MonthComparisonCase(
    'returnsUnchanged_whenNonzeroMonthsAreEqual',
    400,
    400,
    0,
    MonthComparisonState.unchanged,
    0,
    'D1=F,D3=F,D4=F',
  ),
  MonthComparisonCase(
    'returnsDecreased_whenCurrentIsZeroAndPreviousIsPositive',
    0,
    400,
    -400,
    MonthComparisonState.decreased,
    -100,
    'D1=F,D3=F,D4=T',
  ),
];

class ReportFilterCase {
  const ReportFilterCase(
    this.name,
    this.input,
    this.description,
    this.error,
    this.path, {
    this.fromDay = 1,
    this.toDay = 31,
  });
  final String name, description, path;
  final ReportInput input;
  final DomainErrorCode? error;
  final int fromDay, toDay;
}

const reportFilterCases = [
  ReportFilterCase(
    'returnsRangeRequired_whenFromIsNull',
    ReportInput(fromDate: null, toDate: '2026-10-31', format: 'csv'),
    'from=null,to=2026-10-31,csv',
    DomainErrorCode.reportDateRangeRequired,
    'R1=T',
  ),
  ReportFilterCase(
    'returnsRangeRequired_whenFromIsWhitespace',
    ReportInput(fromDate: ' \t ', toDate: '2026-10-31', format: 'csv'),
    'from=" \\t ",to=2026-10-31,csv',
    DomainErrorCode.reportDateRangeRequired,
    'R1=F,R2=T',
  ),
  ReportFilterCase(
    'returnsRangeRequired_whenToIsNull',
    ReportInput(fromDate: '2026-10-01', toDate: null, format: 'csv'),
    'from=2026-10-01,to=null,csv',
    DomainErrorCode.reportDateRangeRequired,
    'R1=F,R2=F,R3=T',
  ),
  ReportFilterCase(
    'returnsRangeRequired_whenToIsEmpty',
    ReportInput(fromDate: '2026-10-01', toDate: '', format: 'csv'),
    'from=2026-10-01,to="",csv',
    DomainErrorCode.reportDateRangeRequired,
    'R1=F,R2=F,R3=F,R4=T',
  ),
  ReportFilterCase(
    'returnsInvalidFormat_whenFormatIsUnsupported',
    ReportInput(fromDate: '2026-10-01', toDate: '2026-10-31', format: 'xls'),
    '2026-10-01..31,format=xls',
    DomainErrorCode.invalidReportFormat,
    'R1..R4=F,R5=T; RF=default',
  ),
  ReportFilterCase(
    'returnsInvalidDate_whenFromCalendarIsInvalid',
    ReportInput(fromDate: '2026-02-30', toDate: '2026-10-31', format: 'csv'),
    'from=2026-02-30,to=2026-10-31,csv',
    DomainErrorCode.invalidDate,
    'R1..R5=F,R6=T; F1=T',
  ),
  ReportFilterCase(
    'returnsInvalidDate_whenToCalendarIsInvalid',
    ReportInput(fromDate: '2026-10-01', toDate: '2026-10-32', format: 'csv'),
    'from=2026-10-01,to=2026-10-32,csv',
    DomainErrorCode.invalidDate,
    'R1..R5=F,R6=T; F1=F,F2=T',
  ),
  ReportFilterCase(
    'returnsReversedRange_whenFromExceedsTo',
    ReportInput(fromDate: '2026-10-09', toDate: '2026-10-08', format: 'csv'),
    'from=2026-10-09,to=2026-10-08,csv',
    DomainErrorCode.reversedDateRange,
    'R1..R5=F,R6=T; F1=F,F2=F,F3=T',
  ),
  ReportFilterCase(
    'returnsInvalidType_whenTypeIsUnsupported',
    ReportInput(
      fromDate: '2026-10-01',
      toDate: '2026-10-31',
      format: 'csv',
      transactionType: 'other',
    ),
    '2026-10-01..31,csv,type=other',
    DomainErrorCode.invalidTransactionType,
    'R1..R5=F,R6=T; F1..F3=F,F4=T,F5=T',
  ),
  ReportFilterCase(
    'returnsValid_whenOptionalFiltersAreNull',
    ReportInput(fromDate: '2026-10-01', toDate: '2026-10-31', format: 'csv'),
    '2026-10-01..31,csv,type/category=null',
    null,
    'R1..R6=F; RF=csv; F1..F4=F',
  ),
  ReportFilterCase(
    'returnsValid_whenDatesAreEqualAndFormatIsPdf',
    ReportInput(fromDate: '2026-10-08', toDate: '2026-10-08', format: 'pdf'),
    '2026-10-08..08,pdf',
    null,
    'R1..R6=F; RF=pdf; F1..F4=F',
    fromDay: 8,
    toDay: 8,
  ),
  ReportFilterCase(
    'preservesCategoryAndIncomeType_whenFieldsAreValid',
    ReportInput(
      fromDate: '2026-10-01',
      toDate: '2026-10-31',
      format: 'csv',
      transactionType: 'income',
      categoryId: 'expense-category',
    ),
    '2026-10-01..31,csv,income,expense-category',
    null,
    'R1..R6=F; F1..F3=F,F4=T,F5=F',
  ),
  ReportFilterCase(
    'preservesExpenseType_whenFieldsAreValid',
    ReportInput(
      fromDate: '2026-10-01',
      toDate: '2026-10-31',
      format: 'pdf',
      transactionType: 'expense',
    ),
    '2026-10-01..31,pdf,expense',
    null,
    'R1..R6=F; F1..F3=F,F4=T,F5=F',
  ),
  ReportFilterCase(
    'returnsRangeRequired_beforeInvalidCalendarAndFormat',
    ReportInput(fromDate: 'bad', toDate: null, format: 'xls'),
    'from=bad,to=null,format=xls',
    DomainErrorCode.reportDateRangeRequired,
    'R1=F,R2=F,R3=T; later checks not reached',
  ),
  ReportFilterCase(
    'returnsInvalidFormat_beforeInvalidDate',
    ReportInput(fromDate: 'bad', toDate: '2026-10-31', format: 'xls'),
    'from=bad,to=2026-10-31,format=xls',
    DomainErrorCode.invalidReportFormat,
    'R1..R4=F,R5=T; F not reached',
  ),
];

class CsvCase {
  const CsvCase(
    this.name,
    this.value,
    this.expected,
    this.path, {
    this.alwaysQuote = false,
  });
  final String name, value, expected, path;
  final bool alwaysQuote;
}

const csvCases = [
  CsvCase(
    'returnsEmpty_whenValueIsEmptyAndNotForced',
    '',
    '',
    'E1=T,E2=T; Q1..Q7=F',
  ),
  CsvCase(
    'returnsUnchanged_whenPlainVietnameseTextNeedsNoQuotes',
    'Tiền điện',
    'Tiền điện',
    'E1=T,E2=T; Q1..Q7=F',
  ),
  CsvCase(
    'returnsQuoted_whenAlwaysQuoteIsTrue',
    'Tiền điện',
    '"Tiền điện"',
    'E1=F,E2=F; Q not called',
    alwaysQuote: true,
  ),
  CsvCase(
    'returnsQuotedEmpty_whenAlwaysQuoteIsTrue',
    '',
    '""',
    'E1=F,E2=F; Q not called',
    alwaysQuote: true,
  ),
  CsvCase(
    'quotesCell_whenValueContainsComma',
    'a,b',
    '"a,b"',
    'E1=T,E2=F; Q1=F,Q2=T',
  ),
  CsvCase(
    'quotesCell_whenValueContainsNewline',
    'a\nb',
    '"a\nb"',
    'E1=T,E2=F; Q1=F,Q2=F,Q3=T',
  ),
  CsvCase(
    'quotesCell_whenValueContainsCarriageReturn',
    'a\rb',
    '"a\rb"',
    'E1=T,E2=F; Q1..Q3=F,Q4=T',
  ),
  CsvCase(
    'doublesQuotes_whenValueContainsQuote',
    'a"b',
    '"a""b"',
    'E1=T,E2=F; Q1..Q4=F,Q5=T',
  ),
  CsvCase(
    'quotesCell_whenValueHasLeadingSpace',
    ' text',
    '" text"',
    'E1=T,E2=F; Q1..Q5=F,Q6=T',
  ),
  CsvCase(
    'quotesCell_whenValueHasTrailingSpace',
    'text ',
    '"text "',
    'E1=T,E2=F; Q1..Q6=F,Q7=T',
  ),
  CsvCase(
    'quotesCell_whenValueHasSanitizedFormulaMarker',
    "'\t=1+2",
    '"\'\t=1+2"',
    'E1=T,E2=F; Q1=T',
  ),
  CsvCase(
    'doublesQuotes_whenForcedEvenWithoutDelimiter',
    'a"b',
    '"a""b"',
    'E1=F,E2=F; Q not called',
    alwaysQuote: true,
  ),
];

class NextDateCase {
  const NextDateCase(
    this.name,
    this.year,
    this.month,
    this.day,
    this.frequency,
    this.nextYear,
    this.nextMonth,
    this.nextDay,
    this.path, {
    this.error,
  });
  final String name, path;
  final int year, month, day;
  final RecurringFrequency frequency;
  final int? nextYear, nextMonth, nextDay;
  final DomainErrorCode? error;
}

const nextDateCases = [
  NextDateCase(
    'returnsNextDay_whenFrequencyIsDay',
    2026,
    10,
    8,
    RecurringFrequency.day,
    2026,
    10,
    9,
    'N=day; AD=normal',
  ),
  NextDateCase(
    'crossesYear_whenDayIsDecember31',
    2026,
    12,
    31,
    RecurringFrequency.day,
    2027,
    1,
    1,
    'N=day; AD=normal',
  ),
  NextDateCase(
    'returnsSevenDaysLater_whenFrequencyIsWeek',
    2026,
    10,
    28,
    RecurringFrequency.week,
    2026,
    11,
    4,
    'N=week; AD=normal',
  ),
  NextDateCase(
    'keepsDay_whenNextMonthHasThatDay',
    2026,
    10,
    8,
    RecurringFrequency.month,
    2026,
    11,
    8,
    'N=month; MP1=F,MP2=F',
  ),
  NextDateCase(
    'crossesYear_whenMonthIsDecember',
    2026,
    12,
    8,
    RecurringFrequency.month,
    2027,
    1,
    8,
    'N=month; MP1=T,MP2=F',
  ),
  NextDateCase(
    'clampsToFebruary28_inNonLeapYear',
    2026,
    1,
    31,
    RecurringFrequency.month,
    2026,
    2,
    28,
    'N=month; MP1=F,MP2=T',
  ),
  NextDateCase(
    'clampsToFebruary29_inLeapYear',
    2028,
    1,
    31,
    RecurringFrequency.month,
    2028,
    2,
    29,
    'N=month; MP1=F,MP2=T',
  ),
  NextDateCase(
    'returnsInvalidDate_whenNextDayExceedsCalendarRange',
    275760,
    9,
    13,
    RecurringFrequency.day,
    null,
    null,
    null,
    'N=day; AD=ArgumentError catch',
    error: DomainErrorCode.invalidDate,
  ),
  NextDateCase(
    'returnsInvalidDate_whenNextWeekExceedsCalendarRange',
    275760,
    9,
    13,
    RecurringFrequency.week,
    null,
    null,
    null,
    'N=week; AD=ArgumentError catch',
    error: DomainErrorCode.invalidDate,
  ),
  NextDateCase(
    'returnsInvalidDate_whenNextMonthExceedsCalendarRange',
    275760,
    9,
    13,
    RecurringFrequency.month,
    null,
    null,
    null,
    'N=month; MP1=F; MP=ArgumentError catch',
    error: DomainErrorCode.invalidDate,
  ),
];

enum ProcessorScenario {
  noLogin,
  foreignOwner,
  paused,
  notDue,
  readFailure,
  processed,
  processedOverdue,
  expired,
  missingCategory,
  categoryFailure,
  wrongId,
  foreignCategory,
  wrongType,
  nextDateFailure,
  sessionChanged,
  sessionLoggedOut,
  saveFailure,
  today,
  overdue,
  beforeEnd,
  onEnd,
  noEnd,
  replay,
  concurrent,
}

class ProcessorCase {
  const ProcessorCase(
    this.name,
    this.scenario,
    this.input,
    this.path, {
    this.error,
    this.outcome,
  });
  final String name, input, path;
  final ProcessorScenario scenario;
  final DomainErrorCode? error;
  final OccurrenceOutcome? outcome;
}

const processorCases = [
  ProcessorCase(
    'returnsUnauthenticated_withoutOccurrenceRead_whenNoLogin',
    ProcessorScenario.noLogin,
    'session=null; active due schedule',
    'P1=T',
    error: DomainErrorCode.unauthenticated,
  ),
  ProcessorCase(
    'returnsDenied_withoutOccurrenceRead_whenScheduleOwnerDiffers',
    ProcessorScenario.foreignOwner,
    'session=a,owner=b',
    'P1=F,P2=T',
    error: DomainErrorCode.permissionDenied,
  ),
  ProcessorCase(
    'returnsPaused_withoutOccurrenceRead_whenScheduleIsPaused',
    ProcessorScenario.paused,
    'paused,due today',
    'P1=F,P2=F,P3=T',
    outcome: OccurrenceOutcome.paused,
  ),
  ProcessorCase(
    'returnsNotDue_withoutOccurrenceRead_whenDueDateIsTomorrow',
    ProcessorScenario.notDue,
    'active,today=08/10/2026,due=09/10',
    'P1..P3=F,P4=T',
    outcome: OccurrenceOutcome.notDue,
  ),
  ProcessorCase(
    'returnsReadError_withoutCategoryRead_whenOccurrenceLookupFails',
    ProcessorScenario.readFailure,
    'isProcessed=Failure(networkFailure)',
    'P1..P4=F,P5=T',
    error: DomainErrorCode.networkFailure,
  ),
  ProcessorCase(
    'returnsAlreadyProcessed_withoutCategoryRead_whenMarkerExists',
    ProcessorScenario.processed,
    'isProcessed=Success(true)',
    'P1..P5=F,P6=T',
    outcome: OccurrenceOutcome.alreadyProcessed,
  ),
  ProcessorCase(
    'returnsAlreadyProcessed_withoutCategoryRead_whenOverdueMarkerExists',
    ProcessorScenario.processedOverdue,
    'today=08/10,due=07/10,marker for 07/10 exists',
    'P1..P5=F,P6=T; positive due comparison',
    outcome: OccurrenceOutcome.alreadyProcessed,
  ),
  ProcessorCase(
    'returnsExpired_withoutCategoryRead_whenDueExceedsEndDate',
    ProcessorScenario.expired,
    'due=08/10,end=07/10',
    'P1..P6=F,P7=T',
    outcome: OccurrenceOutcome.expired,
  ),
  ProcessorCase(
    'returnsCategoryNotFound_withoutCommit_whenCategoryIsMissing',
    ProcessorScenario.missingCategory,
    'category lookup=Failure(notFound)',
    'P1..P7=F,P8=T; RC1=T,RC2=T',
    error: DomainErrorCode.transactionCategoryNotFound,
  ),
  ProcessorCase(
    'returnsCategoryReadError_withoutCommit_whenCategoryLoadFails',
    ProcessorScenario.categoryFailure,
    'category lookup=Failure(networkFailure)',
    'P1..P7=F,P8=T; RC1=T,RC2=F',
    error: DomainErrorCode.networkFailure,
  ),
  ProcessorCase(
    'returnsInvalidData_withoutCommit_whenCategoryIdDiffers',
    ProcessorScenario.wrongId,
    'lookup ID=wrong,expected=e',
    'P1..P7=F,P8=T; RC1=F,RC3=T',
    error: DomainErrorCode.invalidData,
  ),
  ProcessorCase(
    'returnsDenied_withoutCommit_whenCategoryOwnerDiffers',
    ProcessorScenario.foreignCategory,
    'lookup ID=e,owner=b,session=a',
    'P1..P7=F,P8=T; RC1=F,RC3=F; TC2=T',
    error: DomainErrorCode.permissionDenied,
  ),
  ProcessorCase(
    'returnsTypeMismatch_withoutCommit_whenCategoryIsIncomeForExpense',
    ProcessorScenario.wrongType,
    'income category,expense schedule',
    'P1..P7=F,P8=T; RC1=F,RC3=F; TC4=T',
    error: DomainErrorCode.transactionCategoryTypeMismatch,
  ),
  ProcessorCase(
    'returnsInvalidDate_withoutCommit_whenNextDateIsUnrepresentable',
    ProcessorScenario.nextDateFailure,
    'today=due=275760-09-13,DAY',
    'P1..P8=F,P9=T; AD=ArgumentError catch',
    error: DomainErrorCode.invalidDate,
  ),
  ProcessorCase(
    'returnsUnauthenticated_withoutCommit_whenSessionChangesAfterCategoryRead',
    ProcessorScenario.sessionChanged,
    'captured uid=a,session becomes b after lookup',
    'P1..P9=F,P10=T',
    error: DomainErrorCode.unauthenticated,
  ),
  ProcessorCase(
    'returnsUnauthenticated_withoutCommit_whenSessionLogsOutAfterCategoryRead',
    ProcessorScenario.sessionLoggedOut,
    'captured uid=a,session becomes null after lookup',
    'P1..P9=F,P10=T',
    error: DomainErrorCode.unauthenticated,
  ),
  ProcessorCase(
    'returnsSaveError_withoutPartialState_whenAtomicCommitFails',
    ProcessorScenario.saveFailure,
    'commit=Failure(networkFailure)',
    'P1..P10=F; commit Failure',
    error: DomainErrorCode.networkFailure,
  ),
  ProcessorCase(
    'returnsCreated_andCommitsDueDate_whenDueIsToday',
    ProcessorScenario.today,
    'today=due=08/10,amount=100',
    'P1..P10=F; commit Success',
    outcome: OccurrenceOutcome.created,
  ),
  ProcessorCase(
    'returnsCreated_withOriginalDueDate_whenOccurrenceIsOverdue',
    ProcessorScenario.overdue,
    'today=08/10,due=07/10',
    'P1..P10=F; due comparison>0',
    outcome: OccurrenceOutcome.created,
  ),
  ProcessorCase(
    'returnsCreated_whenDueIsBeforeEndDate',
    ProcessorScenario.beforeEnd,
    'due=08/10,end=09/10',
    'P1..P10=F; W1=F,W2=F',
    outcome: OccurrenceOutcome.created,
  ),
  ProcessorCase(
    'returnsCreated_whenDueEqualsEndDate',
    ProcessorScenario.onEnd,
    'due=end=08/10',
    'P1..P10=F; W1=F,W2=F (comparison=0)',
    outcome: OccurrenceOutcome.created,
  ),
  ProcessorCase(
    'returnsCreated_whenEndDateIsNull',
    ProcessorScenario.noEnd,
    'due=08/10,end=null',
    'P1..P10=F; W1=T',
    outcome: OccurrenceOutcome.created,
  ),
  ProcessorCase(
    'returnsAlreadyProcessed_andDoesNotDuplicate_whenSameOccurrenceRunsTwice',
    ProcessorScenario.replay,
    'same schedule object processed twice',
    'first P1..P10=F; second P1..P5=F,P6=T',
    outcome: OccurrenceOutcome.alreadyProcessed,
  ),
  ProcessorCase(
    'createsOneTransaction_whenSameOccurrenceRunsConcurrently',
    ProcessorScenario.concurrent,
    'two concurrent calls, same occurrence key',
    'P1..P10=F; atomic commit created/alreadyProcessed',
    outcome: OccurrenceOutcome.created,
  ),
];

List<WhiteBoxMatrixRow> whiteBoxMatrixRows() {
  final rows = <WhiteBoxMatrixRow>[];
  for (final function in amountFunctions) {
    for (final data in amountCases) {
      final error = expectedAmountError(function, data.expected);
      var path = data.path;
      if (function == 'validateContributionAmount') {
        path = '${contributionPath(data.expected)}; called savings: $path';
      }
      rows.add(
        WhiteBoxMatrixRow(
          function,
          function == 'validateContributionAmount'
              ? 'C1..C3 + A/M helper'
              : 'A1..A5 + M1/M2',
          '${function}_${data.suffix}',
          data.input,
          error == null ? 'Success(${data.amount})' : 'Failure(${error.name})',
          path,
        ),
      );
    }
  }
  for (final data in transactionDateCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'validateTransactionDate',
        'TD1,TD2',
        'validateTransactionDate_${data.name}',
        'date=${data.day == null ? 'null' : '2026-10-${data.day}'},today=2026-10-08',
        data.error == null
            ? 'Success(original date)'
            : 'Failure(${data.error!.name})',
        data.path,
      ),
    );
  }
  for (final data in transactionCategoryCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'validateCategoryForTransaction',
        'TC1,TC2,switch,TC3/TC4',
        'validateCategoryForTransaction_${data.name}',
        'category=${data.kind},categoryOwner=${data.owner},session=a,type=${data.transactionType}',
        data.error == null
            ? 'Success(original category)'
            : 'Failure(${data.error!.name})',
        data.path,
      ),
    );
  }
  for (final data in processorCases) {
    String expected;
    if (data.scenario == ProcessorScenario.concurrent) {
      expected =
          '[Success(created),Success(alreadyProcessed)], any order; one transaction/receipt/marker';
    } else if (data.error != null) {
      expected = 'Failure(${data.error!.name}); no partial writes';
    } else {
      expected = 'Success(${data.outcome!.name}); state assertions in test';
    }
    rows.add(
      WhiteBoxMatrixRow(
        'processOccurrence',
        'P1..P10 + called helpers',
        'processOccurrence_${data.name}',
        data.input,
        expected,
        data.path,
      ),
    );
  }
  for (final data in nextDateCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'calculateNextDueDate',
        'N switch + AD/MP',
        'calculateNextDueDate_${data.name}',
        '${data.year}-${data.month}-${data.day},${data.frequency.name}',
        data.error == null
            ? 'Success(${data.nextYear}-${data.nextMonth}-${data.nextDay})'
            : 'Failure(${data.error!.name})',
        data.path,
      ),
    );
  }
  for (final data in budgetStatusCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'calculateBudgetStatus',
        'B1,B2,B3',
        'calculateBudgetStatus_${data.name}',
        'limit=1000000,spent=${data.spent}',
        'BudgetStatus.${data.status}',
        data.path,
      ),
    );
  }
  for (final data in monthComparisonCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'calculateMonthComparison',
        'D1,D2,D3,D4',
        'calculateMonthComparison_${data.name}',
        'current=${data.current},previous=${data.previous}',
        '${data.state.name},difference=${data.difference},percentage=${data.percentage}',
        data.path,
      ),
    );
  }
  for (final data in reportFilterCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'validateReportFilter',
        'R1..R6 + RF/F helpers',
        'validateReportFilter_${data.name}',
        data.description,
        data.error == null
            ? 'Success(parsed fields, no ownership lookup)'
            : 'Failure(${data.error!.name})',
        data.path,
      ),
    );
  }
  for (final data in csvCases) {
    rows.add(
      WhiteBoxMatrixRow(
        'escapeCsvValue',
        'E1,E2 + Q1..Q7',
        'escapeCsvValue_${data.name}',
        'String ${jsonEncode(data.value)},alwaysQuote=${data.alwaysQuote}',
        data.expected,
        data.path,
      ),
    );
  }
  return rows;
}
