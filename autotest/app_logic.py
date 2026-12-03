from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, datetime, timedelta, timezone
from enum import Enum
import csv
import io
import re
from typing import Any, Callable, Generic, Iterable, Optional, TypeVar

T = TypeVar("T")

VIETNAM_TZ = timezone(timedelta(hours=7))

CSV_REPORT_HEADERS = [
    "Ngày giao dịch",
    "Loại",
    "Danh mục",
    "Số tiền",
    "Ghi chú",
]

PDF_REPORT_TITLE = "BÁO CÁO THU CHI CÁ NHÂN"
PDF_REPORT_HEADERS = ["Ngày", "Loại", "Danh mục", "Số tiền", "Ghi chú"]
PDF_NO_DATA_MESSAGE = "Không phát sinh giao dịch trong kỳ"


@dataclass(frozen=True)
class Success(Generic[T]):
    value: T


@dataclass(frozen=True)
class Failure(Generic[T]):
    code: str


DomainResult = Success[T] | Failure[T]


@dataclass(frozen=True, order=True)
class CalendarDate:
    year: int
    month: int
    day: int

    @staticmethod
    def create(year: int, month: int, day: int) -> DomainResult[CalendarDate]:
        if isinstance(year, bool) or isinstance(month, bool) or isinstance(day, bool):
            return Failure("invalidDate")
        try:
            normalized = date(year, month, day)
        except ValueError:
            return Failure("invalidDate")
        return Success(CalendarDate(normalized.year, normalized.month, normalized.day))

    @staticmethod
    def from_datetime(value: datetime) -> CalendarDate:
        return CalendarDate(value.year, value.month, value.day)


def D(year: int, month: int, day: int) -> CalendarDate:
    res = CalendarDate.create(year, month, day)
    if isinstance(res, Failure):
        raise ValueError(f"Invalid CalendarDate: {year}-{month}-{day}")
    return res.value


class TransactionType(str, Enum):
    income = "income"
    expense = "expense"


class CategoryType(str, Enum):
    income = "income"
    expense = "expense"


@dataclass(frozen=True)
class Category:
    id: str
    owner_id: str
    name: str
    type: CategoryType


@dataclass(frozen=True)
class TransactionDraft:
    type: TransactionType
    amount: int
    category_id: str
    transaction_date: CalendarDate
    note: str = ""
    category_name: str = ""


@dataclass(frozen=True)
class FinancialTransaction:
    id: str
    owner_id: str
    request_id: str
    draft: TransactionDraft


def validate_vnd_amount(amount: int) -> DomainResult[int]:
    if amount < 1:
        return Failure("amountBelowMinimum")
    if amount > 1_000_000_000:
        return Failure("amountAboveMaximum")
    return Success(amount)


def validate_transaction_amount(raw: Any) -> DomainResult[int]:
    if raw is None:
        return Failure("transactionAmountRequired")
    if isinstance(raw, int) and not isinstance(raw, bool):
        return validate_vnd_amount(raw)
    if not isinstance(raw, str):
        return Failure("transactionAmountNotInteger")
    value = raw.strip()
    if not value:
        return Failure("transactionAmountRequired")
    if not re.fullmatch(r"[+-]?\d+", value):
        return Failure("transactionAmountNotInteger")
    return validate_vnd_amount(int(value, 10))


def validate_transaction_type(raw_type: Optional[str]) -> DomainResult[TransactionType]:
    if raw_type is None or raw_type == "":
        return Failure("transactionTypeRequired")
    if raw_type == "income":
        return Success(TransactionType.income)
    if raw_type == "expense":
        return Success(TransactionType.expense)
    return Failure("invalidTransactionType")


def parse_transaction_date(raw: Optional[str]) -> DomainResult[CalendarDate]:
    if raw is None:
        return Failure("transactionDateRequired")
    value = raw.strip()
    if not value:
        return Failure("transactionDateRequired")
    match = re.fullmatch(r"([+-]?\d+)-(\d{1,2})-(\d{1,2})", value)
    if match is None:
        return Failure("invalidDate")
    try:
        year = int(match.group(1), 10)
        month = int(match.group(2), 10)
        day = int(match.group(3), 10)
    except ValueError:
        return Failure("invalidDate")
    return CalendarDate.create(year, month, day)


def validate_date_range(
    from_date: Optional[CalendarDate],
    to_date: Optional[CalendarDate],
) -> DomainResult[None]:
    if from_date is None or to_date is None:
        return Success(None)
    if from_date > to_date:
        return Failure("reversedDateRange")
    return Success(None)


def matches_date(
    tx_date: CalendarDate,
    from_date: Optional[CalendarDate],
    to_date: Optional[CalendarDate],
) -> bool:
    if from_date is not None and tx_date < from_date:
        return False
    if to_date is not None and tx_date > to_date:
        return False
    return True


def matches_type(
    tx_type: TransactionType,
    selected: Optional[TransactionType],
) -> bool:
    if selected is None:
        return True
    return tx_type == selected


def matches_category(category_id: str, selected: Optional[str]) -> bool:
    if selected is None:
        return True
    return category_id == selected


# =====================================================================
# DASHBOARD DOMAIN LOGIC
# =====================================================================


class DashboardFilterMode(str, Enum):
    month = "month"
    range = "range"


@dataclass(frozen=True)
class DashboardFilterInput:
    mode: DashboardFilterMode = DashboardFilterMode.month
    month: Any = None
    year: Any = None
    from_date: Optional[str] = None
    to_date: Optional[str] = None


@dataclass(frozen=True)
class DashboardPeriod:
    from_date: CalendarDate
    to_date: CalendarDate


@dataclass(frozen=True)
class CategoryExpense:
    category_id: str
    category_name: str
    amount: int
    share: float


class MonthComparisonState(str, Enum):
    noExpenses = "noExpenses"
    noBaseline = "noBaseline"
    increased = "increased"
    decreased = "decreased"
    unchanged = "unchanged"


@dataclass(frozen=True)
class MonthComparison:
    current_expense: int
    previous_expense: int
    difference: int
    state: MonthComparisonState
    percentage_change: Optional[float]


@dataclass(frozen=True)
class DashboardSummary:
    period: DashboardPeriod
    total_income: int
    total_expense: int
    balance_difference: int
    categories: list[CategoryExpense]
    comparison: MonthComparison
    comparison_current_period: DashboardPeriod
    comparison_previous_period: DashboardPeriod


def _parse_period_int(raw: Any) -> DomainResult[int]:
    if isinstance(raw, int) and not isinstance(raw, bool):
        return Success(raw)
    if not isinstance(raw, str):
        return Failure("invalidBudgetPeriod")
    value = raw.strip()
    if not re.fullmatch(r"[+-]?\d+", value):
        return Failure("invalidBudgetPeriod")
    return Success(int(value, 10))


def validate_budget_period(month: Any, year: Any) -> DomainResult[tuple[int, int]]:
    checked_month = _parse_period_int(month)
    if isinstance(checked_month, Failure):
        return Failure("invalidBudgetPeriod")
    m = checked_month.value
    if m < 1 or m > 12:
        return Failure("invalidBudgetPeriod")
    checked_year = _parse_period_int(year)
    if isinstance(checked_year, Failure):
        return Failure("invalidBudgetPeriod")
    y = checked_year.value
    if isinstance(CalendarDate.create(y, m, 1), Failure):
        return Failure("invalidBudgetPeriod")
    return Success((m, y))


def dashboard_month_period(month: Any, year: Any) -> DomainResult[DashboardPeriod]:
    checked = validate_budget_period(month, year)
    if isinstance(checked, Failure):
        return Failure("invalidDashboardPeriod")
    m, y = checked.value
    start = CalendarDate.create(y, m, 1)
    if isinstance(start, Failure):
        return Failure("invalidDashboardPeriod")
    if m == 12:
        next_first = date(y + 1, 1, 1)
    else:
        next_first = date(y, m + 1, 1)
    last_day = next_first - timedelta(days=1)
    end = CalendarDate.create(last_day.year, last_day.month, last_day.day)
    if isinstance(end, Failure):
        return Failure("invalidDashboardPeriod")
    return Success(DashboardPeriod(from_date=start.value, to_date=end.value))


def validate_dashboard_filter(
    filter_input: DashboardFilterInput,
    today: CalendarDate,
) -> DomainResult[DashboardPeriod]:
    if filter_input.mode == DashboardFilterMode.month:
        m = today.month if filter_input.month is None else filter_input.month
        y = today.year if filter_input.year is None else filter_input.year
        return dashboard_month_period(m, y)
    from_res = parse_transaction_date(filter_input.from_date)
    if isinstance(from_res, Failure):
        return Failure(from_res.code)
    to_res = parse_transaction_date(filter_input.to_date)
    if isinstance(to_res, Failure):
        return Failure(to_res.code)
    first = from_res.value
    last = to_res.value
    range_res = validate_date_range(first, last)
    if isinstance(range_res, Failure):
        return Failure(range_res.code)
    return Success(DashboardPeriod(from_date=first, to_date=last))


def select_dashboard_transactions(
    transactions: Iterable[FinancialTransaction],
    owner_id: str,
    period: DashboardPeriod,
    tx_type: TransactionType,
) -> list[FinancialTransaction]:
    selected: list[FinancialTransaction] = []
    seen: set[str] = set()
    for item in transactions:
        if item.owner_id != owner_id:
            continue
        if item.draft.type != tx_type:
            continue
        if not matches_date(item.draft.transaction_date, period.from_date, period.to_date):
            continue
        if isinstance(validate_transaction_amount(item.draft.amount), Failure):
            continue
        if item.id in seen:
            continue
        seen.add(item.id)
        selected.append(item)
    return selected


def calculate_total_income(
    transactions: Iterable[FinancialTransaction],
    owner_id: str,
    period: DashboardPeriod,
) -> int:
    return sum(
        item.draft.amount
        for item in select_dashboard_transactions(
            transactions=transactions,
            owner_id=owner_id,
            period=period,
            tx_type=TransactionType.income,
        )
    )


def calculate_total_expense(
    transactions: Iterable[FinancialTransaction],
    owner_id: str,
    period: DashboardPeriod,
) -> int:
    return sum(
        item.draft.amount
        for item in select_dashboard_transactions(
            transactions=transactions,
            owner_id=owner_id,
            period=period,
            tx_type=TransactionType.expense,
        )
    )


def calculate_difference(total_income: int, total_expense: int) -> int:
    return total_income - total_expense


def calculate_category_share(category_expense: int, total_expense: int) -> float:
    if total_expense == 0:
        return 0.0
    return category_expense / total_expense * 100.0


def group_expenses_by_category(
    transactions: Iterable[FinancialTransaction],
    owner_id: str,
    period: DashboardPeriod,
) -> list[CategoryExpense]:
    totals: dict[str, int] = {}
    names: dict[str, str] = {}
    total = 0
    for item in select_dashboard_transactions(
        transactions=transactions,
        owner_id=owner_id,
        period=period,
        tx_type=TransactionType.expense,
    ):
        cid = item.draft.category_id
        totals[cid] = totals.get(cid, 0) + item.draft.amount
        if cid not in names:
            names[cid] = item.draft.category_name
        total += item.draft.amount

    groups = [
        CategoryExpense(
            category_id=cid,
            category_name=names[cid],
            amount=amount,
            share=calculate_category_share(amount, total),
        )
        for cid, amount in totals.items()
    ]
    groups.sort(key=lambda g: (-g.amount, g.category_id))
    return groups


def calculate_month_comparison(
    current_expense: int,
    previous_expense: int,
) -> MonthComparison:
    difference = current_expense - previous_expense
    percentage: Optional[float]
    if previous_expense == 0:
        percentage = None
        if current_expense == 0:
            state = MonthComparisonState.noExpenses
        else:
            state = MonthComparisonState.noBaseline
    else:
        percentage = difference / previous_expense * 100.0
        if difference > 0:
            state = MonthComparisonState.increased
        elif difference < 0:
            state = MonthComparisonState.decreased
        else:
            state = MonthComparisonState.unchanged
    return MonthComparison(
        current_expense=current_expense,
        previous_expense=previous_expense,
        difference=difference,
        state=state,
        percentage_change=percentage,
    )


class DashboardCalculator:
    def calculate(
        self,
        transactions: list[FinancialTransaction],
        owner_id: str,
        period: DashboardPeriod,
        current_month: DashboardPeriod,
        previous_month: DashboardPeriod,
    ) -> DashboardSummary:
        income = calculate_total_income(transactions, owner_id, period)
        expense = calculate_total_expense(transactions, owner_id, period)
        current = calculate_total_expense(transactions, owner_id, current_month)
        previous = calculate_total_expense(transactions, owner_id, previous_month)
        return DashboardSummary(
            period=period,
            total_income=income,
            total_expense=expense,
            balance_difference=calculate_difference(income, expense),
            categories=group_expenses_by_category(transactions, owner_id, period),
            comparison=calculate_month_comparison(
                current_expense=current,
                previous_expense=previous,
            ),
            comparison_current_period=current_month,
            comparison_previous_period=previous_month,
        )


class GetDashboardUseCase:
    def __init__(
        self,
        repository: Any,
        session: Any,
        clock: Any,
        calculator: Optional[DashboardCalculator] = None,
    ) -> None:
        self.repository = repository
        self.session = session
        self.clock = clock
        self.calculator = calculator or DashboardCalculator()

    def call(self, filter_input: DashboardFilterInput) -> DomainResult[DashboardSummary]:
        uid = self.session.current_user_id
        if uid is None:
            return Failure("unauthenticated")
        today = self.clock.today()
        period = validate_dashboard_filter(filter_input, today)
        if isinstance(period, Failure):
            return Failure(period.code)
        current = dashboard_month_period(today.month, today.year)
        if isinstance(current, Failure):
            return Failure(current.code)
        prev_month = today.month - 1
        prev_year = today.year
        if prev_month == 0:
            prev_month = 12
            prev_year -= 1
        previous = dashboard_month_period(prev_month, prev_year)
        if isinstance(previous, Failure):
            return Failure(previous.code)
        tx_res = self.repository.get_all(uid)
        if isinstance(tx_res, Failure):
            return Failure(tx_res.code)
        if self.session.current_user_id != uid:
            return Failure("unauthenticated")
        return Success(
            self.calculator.calculate(
                transactions=tx_res.value,
                owner_id=uid,
                period=period.value,
                current_month=current.value,
                previous_month=previous.value,
            )
        )


# =====================================================================
# REPORTS (CSV / PDF) DOMAIN & DATA LOGIC
# =====================================================================


class ReportFormat(str, Enum):
    csv = "csv"
    pdf = "pdf"


class ReportShareOutcome(str, Enum):
    shared = "shared"
    downloadStarted = "downloadStarted"
    dismissed = "dismissed"


@dataclass(frozen=True)
class ReportInput:
    from_date: Optional[str]
    to_date: Optional[str]
    format: Optional[str]
    transaction_type: Optional[str] = None
    category_id: Optional[str] = None


@dataclass(frozen=True)
class ReportFilter:
    from_date: CalendarDate
    to_date: CalendarDate
    format: ReportFormat
    transaction_type: Optional[TransactionType] = None
    category_id: Optional[str] = None


@dataclass(frozen=True)
class ReportRow:
    date: CalendarDate
    type: TransactionType
    category_name: str
    amount: int
    note: str


@dataclass(frozen=True)
class ReportSummary:
    total_income: int
    total_expense: int
    difference: int


@dataclass(frozen=True)
class ReportData:
    from_date: CalendarDate
    to_date: CalendarDate
    rows: list[ReportRow]
    summary: ReportSummary


@dataclass(frozen=True)
class GeneratedReport:
    format: ReportFormat
    bytes: bytes

    @property
    def mime_type(self) -> str:
        return "text/csv" if self.format == ReportFormat.csv else "application/pdf"


@dataclass(frozen=True)
class ReportArtifact:
    owner_id: str
    name: str
    content: GeneratedReport
    path: Optional[str] = None


def validate_report_format(raw: Optional[str]) -> DomainResult[ReportFormat]:
    if raw == "csv":
        return Success(ReportFormat.csv)
    if raw == "pdf":
        return Success(ReportFormat.pdf)
    return Failure("invalidReportFormat")


def _parse_optional_filter_date(raw: Optional[str]) -> DomainResult[Optional[CalendarDate]]:
    if raw is None or not raw.strip():
        return Success(None)
    return parse_transaction_date(raw)


def validate_report_filter(report_input: ReportInput) -> DomainResult[ReportFilter]:
    if report_input.from_date is None or not report_input.from_date.strip():
        return Failure("reportDateRangeRequired")
    if report_input.to_date is None or not report_input.to_date.strip():
        return Failure("reportDateRangeRequired")

    fmt_res = validate_report_format(report_input.format)
    if isinstance(fmt_res, Failure):
        return Failure(fmt_res.code)

    from_res = _parse_optional_filter_date(report_input.from_date)
    if isinstance(from_res, Failure):
        return Failure(from_res.code)
    to_res = _parse_optional_filter_date(report_input.to_date)
    if isinstance(to_res, Failure):
        return Failure(to_res.code)

    range_res = validate_date_range(from_res.value, to_res.value)
    if isinstance(range_res, Failure):
        return Failure(range_res.code)

    tx_type: Optional[TransactionType] = None
    if report_input.transaction_type is not None:
        type_res = validate_transaction_type(report_input.transaction_type)
        if isinstance(type_res, Failure):
            return Failure(type_res.code)
        tx_type = type_res.value

    return Success(
        ReportFilter(
            from_date=from_res.value,  # type: ignore[arg-type]
            to_date=to_res.value,      # type: ignore[arg-type]
            transaction_type=tx_type,
            category_id=report_input.category_id,
            format=fmt_res.value,
        )
    )


def validate_filter_category(
    result: DomainResult[Category],
    category_id: str,
    owner_id: str,
) -> DomainResult[Category]:
    if isinstance(result, Failure):
        if result.code == "notFound":
            return Failure("transactionCategoryNotFound")
        return Failure(result.code)
    category = result.value
    if category.owner_id != owner_id:
        return Failure("permissionDenied")
    if category.id != category_id:
        return Failure("invalidData")
    return Success(category)


class ReportFilterValidator:
    def __init__(self, categories: Any, session: Any) -> None:
        self.categories = categories
        self.session = session

    def validate(self, report_input: ReportInput) -> DomainResult[ReportFilter]:
        uid = self.session.current_user_id
        if uid is None:
            return Failure("unauthenticated")
        checked = validate_report_filter(report_input)
        if isinstance(checked, Failure):
            return Failure(checked.code)
        rf = checked.value
        if rf.category_id is not None:
            cat_res = self.categories.get(rf.category_id)
            checked_cat = validate_filter_category(cat_res, rf.category_id, uid)
            if isinstance(checked_cat, Failure):
                return Failure(checked_cat.code)
        if self.session.current_user_id != uid:
            return Failure("unauthenticated")
        return Success(rf)


def filter_report_transactions(
    transactions: Iterable[FinancialTransaction],
    owner_id: str,
    report_filter: ReportFilter,
) -> list[FinancialTransaction]:
    selected: list[FinancialTransaction] = []
    seen: set[str] = set()
    for item in transactions:
        if item.owner_id != owner_id:
            continue
        if not matches_date(
            item.draft.transaction_date,
            report_filter.from_date,
            report_filter.to_date,
        ):
            continue
        if not matches_type(item.draft.type, report_filter.transaction_type):
            continue
        if not matches_category(item.draft.category_id, report_filter.category_id):
            continue
        if isinstance(validate_transaction_amount(item.draft.amount), Failure):
            continue
        if item.id in seen:
            continue
        seen.add(item.id)
        selected.append(item)
    selected.sort(key=lambda tx: (tx.draft.transaction_date, tx.id))
    return selected


def build_report_summary(rows: Iterable[ReportRow]) -> ReportSummary:
    income = 0
    expense = 0
    for row in rows:
        if row.type == TransactionType.income:
            income += row.amount
        else:
            expense += row.amount
    return ReportSummary(
        total_income=income,
        total_expense=expense,
        difference=income - expense,
    )


class ReportDataBuilder:
    def build(
        self,
        transactions: Iterable[FinancialTransaction],
        owner_id: str,
        report_filter: ReportFilter,
    ) -> ReportData:
        rows = [
            ReportRow(
                date=item.draft.transaction_date,
                type=item.draft.type,
                category_name=item.draft.category_name,
                amount=item.draft.amount,
                note=item.draft.note,
            )
            for item in filter_report_transactions(transactions, owner_id, report_filter)
        ]
        return ReportData(
            from_date=report_filter.from_date,
            to_date=report_filter.to_date,
            rows=rows,
            summary=build_report_summary(rows),
        )


def report_date_label(value: CalendarDate) -> str:
    return f"{value.day:02d}/{value.month:02d}/{value.year}"


def report_type_label(tx_type: TransactionType) -> str:
    return "Thu" if tx_type == TransactionType.income else "Chi"


def report_vnd(value: int) -> str:
    formatted = f"{abs(value):,}".replace(",", ".")
    return f"-{formatted} ₫" if value < 0 else f"{formatted} ₫"


_LEADING_WS_RE = re.compile(
    r"^[\u0000-\u0020\u007f-\u00a0\u1680\u180e\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\ufeff]+"
)


def sanitize_csv_cell(value: str) -> str:
    if not value:
        return value
    candidate = _LEADING_WS_RE.sub("", value)
    if value.startswith("\t") or value.startswith("\r") or value.startswith("\n"):
        return f"'\t{value}"
    if not candidate:
        return value
    if candidate[0] in ("=", "+", "-", "@", "＝", "＋", "－", "＠"):
        return f"'\t{value}"
    return value


def requires_csv_quotes(value: str) -> bool:
    if value.startswith("'\t"):
        return True
    if "," in value or "\n" in value or "\r" in value or '"' in value:
        return True
    if value.startswith(" ") or value.endswith(" "):
        return True
    return False


def escape_csv_value(value: str, *, always_quote: bool = False) -> str:
    needs_quotes = always_quote or requires_csv_quotes(value)
    if not needs_quotes:
        return value
    escaped = value.replace('"', '""')
    return f'"{escaped}"'


class CsvReportGenerator:
    def generate(self, data: ReportData) -> DomainResult[GeneratedReport]:
        try:
            header_buf = io.StringIO()
            writer = csv.writer(header_buf, lineterminator="")
            writer.writerow(CSV_REPORT_HEADERS)
            lines = [header_buf.getvalue()]
            for row in data.rows:
                lines.append(
                    ",".join(
                        [
                            escape_csv_value(report_date_label(row.date)),
                            escape_csv_value(report_type_label(row.type)),
                            escape_csv_value(
                                sanitize_csv_cell(row.category_name),
                                always_quote=True,
                            ),
                            str(row.amount),
                            escape_csv_value(
                                sanitize_csv_cell(row.note),
                                always_quote=True,
                            ),
                        ]
                    )
                )
            content = "\ufeff" + "\r\n".join(lines) + "\r\n"
            return Success(
                GeneratedReport(
                    format=ReportFormat.csv,
                    bytes=content.encode("utf-8"),
                )
            )
        except Exception:
            return Failure("reportGenerationFailure")


def split_pdf_cell(value: str) -> list[str]:
    chunks: list[str] = []
    buffer: list[str] = []
    count = 0
    lines = 0
    for ch in value:
        buffer.append(ch)
        count += 1
        if ch == "\n":
            lines += 1
        if count >= 100 or lines >= 5:
            text = "".join(buffer)
            cut = len(text)
            if lines < 5:
                matches = list(re.finditer(r"\s+", text))
                if matches:
                    candidate = matches[-1].end()
                    if candidate > len(text) // 2:
                        cut = candidate
            chunks.append(text[:cut])
            remainder = text[cut:]
            buffer = [remainder] if remainder else []
            count = len(remainder)
            lines = remainder.count("\n")
    if buffer:
        remainder_str = "".join(buffer)
        if remainder_str:
            chunks.append(remainder_str)
    if not chunks:
        chunks.append("")
    return chunks


def build_pdf_table_rows(rows: list[ReportRow]) -> list[list[str]]:
    table: list[list[str]] = []
    for row in rows:
        category_parts = split_pdf_cell(row.category_name)
        note_parts = split_pdf_cell(row.note)
        count = max(len(category_parts), len(note_parts))
        for index in range(count):
            date_str = ""
            type_str = ""
            amount_str = ""
            cat_part = ""
            note_part = ""
            if index == 0:
                date_str = report_date_label(row.date)
                type_str = report_type_label(row.type)
                amount_str = report_vnd(row.amount)
            if index < len(category_parts):
                cat_part = category_parts[index]
            if index < len(note_parts):
                note_part = note_parts[index]
            table.append([date_str, type_str, cat_part, amount_str, note_part])
    return table


class PdfReportGenerator:
    """Produces a deterministic multi-page PDF byte payload modeling PdfReportGenerator."""

    ROWS_PER_PAGE = 25

    def __init__(self, should_fail: bool = False) -> None:
        self.should_fail = should_fail

    def generate(self, data: ReportData) -> DomainResult[GeneratedReport]:
        if self.should_fail:
            return Failure("reportGenerationFailure")
        try:
            table_rows = build_pdf_table_rows(data.rows)
            pages = self._paginate(table_rows)
            total_pages = len(pages)
            rendered_pages: list[str] = []
            for page_index, page_rows in enumerate(pages, start=1):
                body_lines = [
                    PDF_REPORT_TITLE,
                    f"Khoảng thời gian: {report_date_label(data.from_date)} - {report_date_label(data.to_date)}",
                ]
                if page_index == 1:
                    body_lines.extend(
                        [
                            f"Tổng thu: {report_vnd(data.summary.total_income)}",
                            f"Tổng chi: {report_vnd(data.summary.total_expense)}",
                            f"Chênh lệch: {report_vnd(data.summary.difference)}",
                        ]
                    )
                body_lines.append(" | ".join(PDF_REPORT_HEADERS))
                if not data.rows:
                    body_lines.append(PDF_NO_DATA_MESSAGE)
                else:
                    for r in page_rows:
                        body_lines.append(" | ".join(r))
                body_lines.append(f"Đơn vị: VND | Trang {page_index}/{total_pages}")
                rendered_pages.append("\n".join(body_lines))

            payload = (
                "%PDF-1.4\n"
                + "\n---PAGE_BREAK---\n".join(rendered_pages)
                + "\n%%EOF\n"
            ).encode("utf-8")
            return Success(GeneratedReport(format=ReportFormat.pdf, bytes=payload))
        except Exception:
            return Failure("reportGenerationFailure")

    def _paginate(self, rows: list[list[str]]) -> list[list[list[str]]]:
        if not rows:
            return [[]]
        return [
            rows[i : i + self.ROWS_PER_PAGE]
            for i in range(0, len(rows), self.ROWS_PER_PAGE)
        ]


class ExportReportUseCase:
    def __init__(
        self,
        transactions: Any,
        validator: ReportFilterValidator,
        artifacts: Any,
        generators: dict[ReportFormat, Any],
        session: Any,
        new_id: Callable[[], str],
        builder: Optional[ReportDataBuilder] = None,
    ) -> None:
        self.transactions = transactions
        self.validator = validator
        self.artifacts = artifacts
        self.generators = generators
        self.session = session
        self.new_id = new_id
        self.builder = builder or ReportDataBuilder()

    def call(self, report_input: ReportInput) -> DomainResult[ReportArtifact]:
        uid = self.session.current_user_id
        if uid is None:
            return Failure("unauthenticated")
        checked = self.validator.validate(report_input)
        if isinstance(checked, Failure):
            return Failure(checked.code)
        if self.session.current_user_id != uid:
            return Failure("unauthenticated")

        tx_res = self.transactions.get_all(uid)
        if isinstance(tx_res, Failure):
            return Failure(tx_res.code)
        if self.session.current_user_id != uid:
            return Failure("unauthenticated")

        rf = checked.value
        data = self.builder.build(tx_res.value, uid, rf)
        generator = self.generators.get(rf.format)
        if generator is None:
            return Failure("invalidReportFormat")

        generated = generator.generate(data)
        if isinstance(generated, Failure):
            return Failure(generated.code)
        if self.session.current_user_id != uid:
            return Failure("unauthenticated")

        content = generated.value
        if content.format != rf.format or len(content.bytes) == 0:
            return Failure("reportGenerationFailure")

        name = f"bao_cao_thu_chi_{self.new_id()}.{rf.format.value}"
        saved = self.artifacts.save(uid, name, content)
        if isinstance(saved, Failure):
            return saved
        artifact = saved.value
        if self.session.current_user_id != uid:
            self.artifacts.delete(artifact)
            return Failure("unauthenticated")
        if artifact.owner_id != uid:
            self.artifacts.delete(artifact)
            return Failure("permissionDenied")
        return saved


def validate_report_artifact_owner(
    artifact: ReportArtifact,
    session: Any,
) -> DomainResult[None]:
    uid = session.current_user_id
    if uid is None:
        return Failure("unauthenticated")
    if artifact.owner_id != uid:
        return Failure("permissionDenied")
    return Success(None)
