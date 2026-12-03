from __future__ import annotations

import csv
import io
import pytest
from pytest import param

from app_logic import (
    CSV_REPORT_HEADERS,
    PDF_NO_DATA_MESSAGE,
    PDF_REPORT_TITLE,
    Category,
    CategoryType,
    CsvReportGenerator,
    D,
    DashboardFilterInput,
    DashboardFilterMode,
    DashboardPeriod,
    DashboardSummary,
    ExportReportUseCase,
    Failure,
    FinancialTransaction,
    GetDashboardUseCase,
    MonthComparison,
    MonthComparisonState,
    PdfReportGenerator,
    ReportArtifact,
    ReportFilter,
    ReportFilterValidator,
    ReportFormat,
    ReportInput,
    ReportRow,
    Success,
    TransactionDraft,
    TransactionType,
    build_pdf_table_rows,
    calculate_category_share,
    calculate_month_comparison,
    escape_csv_value,
    sanitize_csv_cell,
    select_dashboard_transactions,
    validate_report_filter,
)
from fake_repositories import (
    FakeAuthSession,
    FakeClock,
    FakeCategoryRepository,
    FakeReportArtifactRepository,
    FakeReportGenerator,
    FakeTransactionRepository,
)


def make_tx(
    tx_id: str,
    owner_id: str = "u1",
    tx_type: TransactionType = TransactionType.expense,
    amount: int = 100_000,
    category_id: str = "cat_food",
    category_name: str = "Ăn uống",
    tx_date=D(2026, 9, 10),
    note: str = "",
) -> FinancialTransaction:
    return FinancialTransaction(
        id=tx_id,
        owner_id=owner_id,
        request_id=f"req-{tx_id}",
        draft=TransactionDraft(
            type=tx_type,
            amount=amount,
            category_id=category_id,
            category_name=category_name,
            transaction_date=tx_date,
            note=note,
        ),
    )


@pytest.fixture
def session() -> FakeAuthSession:
    return FakeAuthSession("u1")


@pytest.fixture
def clock() -> FakeClock:
    # 2026-09-15 10:00 +07:00
    return FakeClock.from_utc(2026, 9, 15, 3, 0)


@pytest.fixture
def tx_repo() -> FakeTransactionRepository:
    return FakeTransactionRepository()


@pytest.fixture
def cat_repo(session: FakeAuthSession) -> FakeCategoryRepository:
    repo = FakeCategoryRepository(session)
    repo.records.extend(
        [
            Category(id="cat_food", owner_id="u1", name="Ăn uống", type=CategoryType.expense),
            Category(id="cat_move", owner_id="u1", name="Di chuyển", type=CategoryType.expense),
            Category(id="cat_salary", owner_id="u1", name="Lương", type=CategoryType.income),
            Category(id="cat_foreign", owner_id="u2", name="Riêng tư", type=CategoryType.expense),
        ]
    )
    return repo


@pytest.fixture
def artifact_repo() -> FakeReportArtifactRepository:
    return FakeReportArtifactRepository()


# =====================================================================
# CHỨC NĂNG 1: XEM DASHBOARD THỐNG KÊ
# =====================================================================


class Test_Hoan_1_4_1_CalculateMonthComparison:
    @pytest.mark.parametrize(
        "current,previous,diff,percentage,state",
        [
            param(0, 0, 0, None, MonthComparisonState.noExpenses, id="TC01-no-expenses"),
            param(600_000, 0, 600_000, None, MonthComparisonState.noBaseline, id="TC02-no-baseline"),
            param(600_000, 400_000, 200_000, 50.0, MonthComparisonState.increased, id="TC03-increased"),
            param(200_000, 400_000, -200_000, -50.0, MonthComparisonState.decreased, id="TC04-decreased"),
            param(400_000, 400_000, 0, 0.0, MonthComparisonState.unchanged, id="TC05-unchanged"),
            param(0, 400_000, -400_000, -100.0, MonthComparisonState.decreased, id="TC06-decreased-to-zero"),
        ],
    )
    def test_calculate_month_comparison(self, current, previous, diff, percentage, state):
        result = calculate_month_comparison(
            current_expense=current,
            previous_expense=previous,
        )
        assert result == MonthComparison(
            current_expense=current,
            previous_expense=previous,
            difference=diff,
            state=state,
            percentage_change=percentage,
        )


class Test_Hoan_1_4_2_SelectDashboardTransactions:
    PERIOD_OCT = DashboardPeriod(from_date=D(2026, 10, 1), to_date=D(2026, 10, 31))

    def test_tc01_empty_transactions(self):
        selected = select_dashboard_transactions([], "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == []

    def test_tc02_foreign_owner_excluded(self):
        txs = [make_tx("e1", owner_id="u2", tx_date=D(2026, 10, 5))]
        selected = select_dashboard_transactions(txs, "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == []

    def test_tc03_wrong_type_excluded(self):
        txs = [make_tx("i1", tx_type=TransactionType.income, tx_date=D(2026, 10, 5))]
        selected = select_dashboard_transactions(txs, "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == []

    def test_tc04_out_of_period_excluded(self):
        txs = [make_tx("e1", tx_date=D(2026, 11, 1))]
        selected = select_dashboard_transactions(txs, "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == []

    def test_tc05_invalid_amount_excluded(self):
        txs = [make_tx("e1", amount=0, tx_date=D(2026, 10, 5))]
        selected = select_dashboard_transactions(txs, "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == []

    def test_tc06_duplicate_id_deduplicated(self):
        e1 = make_tx("e1", amount=150_000, tx_date=D(2026, 10, 5))
        selected = select_dashboard_transactions([e1, e1], "u1", self.PERIOD_OCT, TransactionType.expense)
        assert [tx.id for tx in selected] == ["e1"]

    def test_tc07_single_valid_item(self):
        e1 = make_tx("e1", amount=250_000, tx_date=D(2026, 10, 5))
        selected = select_dashboard_transactions([e1], "u1", self.PERIOD_OCT, TransactionType.expense)
        assert selected == [e1]

    def test_tc08_multiple_valid_items(self):
        e1 = make_tx("e1", amount=250_000, tx_date=D(2026, 10, 5))
        e2 = make_tx("e2", amount=350_000, tx_date=D(2026, 10, 6))
        selected = select_dashboard_transactions([e1, e2], "u1", self.PERIOD_OCT, TransactionType.expense)
        assert [tx.id for tx in selected] == ["e1", "e2"]


class Test_Hoan_1_4_3_CalculateCategoryShare:
    @pytest.mark.parametrize(
        "category_expense,total_expense,expected",
        [
            param(0, 0, 0.0, id="TC01-total-zero"),
            param(4_000_000, 10_000_000, 40.0, id="TC02-40-percent"),
            param(1_000_000, 3_000_000, 1_000_000 / 3_000_000 * 100.0, id="TC03-one-third"),
            param(5_000_000, 5_000_000, 100.0, id="TC04-100-percent"),
        ],
    )
    def test_calculate_category_share(self, category_expense, total_expense, expected):
        assert calculate_category_share(category_expense, total_expense) == pytest.approx(expected)


class Test_Hoan_1_3_GetDashboard:
    @pytest.mark.parametrize(
        "uid,filter_input,expected_error",
        [
            param(None, DashboardFilterInput(), "unauthenticated", id="TC01-unauthenticated"),
            param("u1", DashboardFilterInput(month=0), "invalidDashboardPeriod", id="INV-month-zero"),
            param("u1", DashboardFilterInput(month=13), "invalidDashboardPeriod", id="INV-month-13"),
            param("u1", DashboardFilterInput(year="bad"), "invalidDashboardPeriod", id="INV-year-bad"),
            param(
                "u1",
                DashboardFilterInput(
                    mode=DashboardFilterMode.range,
                    from_date="2026-02-30",
                    to_date="2026-09-10",
                ),
                "invalidDate",
                id="INV-invalid-calendar-date",
            ),
            param(
                "u1",
                DashboardFilterInput(
                    mode=DashboardFilterMode.range,
                    from_date="2026-09-20",
                    to_date="2026-09-10",
                ),
                "reversedDateRange",
                id="TC02-reversed-date-range",
            ),
        ],
    )
    def test_rejections_before_repository_query(
        self, tx_repo, session, clock, uid, filter_input, expected_error
    ):
        session.current_user_id = uid
        use_case = GetDashboardUseCase(tx_repo, session, clock)
        result = use_case.call(filter_input)
        assert result == Failure(expected_error)
        assert tx_repo.reads == 0

    def test_tc03_same_start_and_end_date_inclusive(self, tx_repo, session, clock):
        tx_repo.add(make_tx("e1", amount=120_000, tx_date=D(2026, 9, 10)))
        tx_repo.add(make_tx("e2", amount=200_000, tx_date=D(2026, 9, 11)))
        use_case = GetDashboardUseCase(tx_repo, session, clock)
        result = use_case.call(
            DashboardFilterInput(
                mode=DashboardFilterMode.range,
                from_date="2026-09-10",
                to_date="2026-09-10",
            )
        )
        assert isinstance(result, Success)
        assert result.value.total_expense == 120_000

    def test_tc04_empty_transactions_returns_zero_totals(self, tx_repo, session, clock):
        result = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput())
        assert isinstance(result, Success)
        summary = result.value
        assert summary.total_income == 0
        assert summary.total_expense == 0
        assert summary.balance_difference == 0
        assert summary.categories == []

    def test_tc05_to_tc07_income_expense_positive_difference(self, tx_repo, session, clock):
        tx_repo.add(make_tx("i1", tx_type=TransactionType.income, amount=10_000_000, category_id="cat_salary", category_name="Lương", tx_date=D(2026, 9, 5)))
        tx_repo.add(make_tx("e1", tx_type=TransactionType.expense, amount=7_000_000, tx_date=D(2026, 9, 6)))
        summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert summary.total_income == 10_000_000
        assert summary.total_expense == 7_000_000
        assert summary.balance_difference == 3_000_000

    def test_tc08_negative_difference_allowed(self, tx_repo, session, clock):
        tx_repo.add(make_tx("i1", tx_type=TransactionType.income, amount=5_000_000, category_id="cat_salary", category_name="Lương", tx_date=D(2026, 9, 5)))
        tx_repo.add(make_tx("e1", tx_type=TransactionType.expense, amount=7_000_000, tx_date=D(2026, 9, 6)))
        summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert summary.balance_difference == -2_000_000

    def test_tc09_foreign_account_isolated(self, tx_repo, session, clock):
        tx_repo.add(make_tx("e1", owner_id="u1", amount=1_000_000, tx_date=D(2026, 9, 6)))
        tx_repo.add(make_tx("e2", owner_id="u2", amount=5_000_000, tx_date=D(2026, 9, 6)))
        summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert summary.total_expense == 1_000_000

    def test_tc10_tc11_category_grouping_and_zero_expense_state(self, tx_repo, session, clock):
        tx_repo.add(make_tx("i1", tx_type=TransactionType.income, amount=12_000_000, category_id="cat_salary", category_name="Lương", tx_date=D(2026, 9, 2)))
        zero_summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert zero_summary.total_expense == 0
        assert zero_summary.categories == []

        tx_repo.add(make_tx("e1", amount=4_000_000, category_id="cat_food", category_name="Ăn uống", tx_date=D(2026, 9, 3)))
        tx_repo.add(make_tx("e2", amount=2_000_000, category_id="cat_move", category_name="Di chuyển", tx_date=D(2026, 9, 4)))
        tx_repo.add(make_tx("e3", amount=3_000_000, category_id="cat_shop", category_name="Mua sắm", tx_date=D(2026, 9, 5)))
        tx_repo.add(make_tx("e4", amount=1_000_000, category_id="cat_other", category_name="Khác", tx_date=D(2026, 9, 6)))
        summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert summary.total_expense == 10_000_000
        assert [(c.category_name, c.amount, c.share) for c in summary.categories] == [
            ("Ăn uống", 4_000_000, 40.0),
            ("Mua sắm", 3_000_000, 30.0),
            ("Di chuyển", 2_000_000, 20.0),
            ("Khác", 1_000_000, 10.0),
        ]

    @pytest.mark.parametrize(
        "aug_amount,sep_amount,expected_state,expected_pct",
        [
            param(5_000_000, 6_000_000, MonthComparisonState.increased, 20.0, id="TC12-increase-20pct"),
            param(5_000_000, 0, MonthComparisonState.decreased, -100.0, id="TC13-decrease-100pct"),
            param(0, 5_000_000, MonthComparisonState.noBaseline, None, id="TC14-no-baseline"),
        ],
    )
    def test_tc12_to_tc14_month_comparison_from_transactions(
        self, tx_repo, session, clock, aug_amount, sep_amount, expected_state, expected_pct
    ):
        if aug_amount > 0:
            tx_repo.add(make_tx("aug", amount=aug_amount, tx_date=D(2026, 8, 15)))
        if sep_amount > 0:
            tx_repo.add(make_tx("sep", amount=sep_amount, tx_date=D(2026, 9, 15)))
        summary = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput()).value
        assert summary.comparison.state == expected_state
        assert summary.comparison.percentage_change == expected_pct

    def test_tc15_load_failure_does_not_return_zero_summary(self, tx_repo, session, clock):
        tx_repo.failure = "networkFailure"
        result = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput())
        assert result == Failure("networkFailure")
        assert not isinstance(result, Success)

    def test_tc16_switch_filter_and_vietnam_january_boundary(self, tx_repo, session):
        # 2025-12-31 17:00 UTC == 2026-01-01 00:00 Vietnam (+07:00)
        vn_new_year = FakeClock.from_utc(2025, 12, 31, 17, 0)
        tx_repo.add(make_tx("dec", amount=3_000_000, tx_date=D(2025, 12, 20)))
        tx_repo.add(make_tx("jan", amount=4_500_000, tx_date=D(2026, 1, 5)))
        use_case = GetDashboardUseCase(tx_repo, session, vn_new_year)

        jan_summary = use_case.call(DashboardFilterInput()).value
        assert jan_summary.period == DashboardPeriod(D(2026, 1, 1), D(2026, 1, 31))
        assert jan_summary.comparison_previous_period == DashboardPeriod(D(2025, 12, 1), D(2025, 12, 31))
        assert jan_summary.total_expense == 4_500_000
        assert jan_summary.comparison.percentage_change == 50.0

        dec_summary = use_case.call(DashboardFilterInput(month=12, year=2025)).value
        assert dec_summary.total_expense == 3_000_000

    def test_dynamic_add_update_delete_and_switch_account(self, tx_repo, session, clock):
        use_case = GetDashboardUseCase(tx_repo, session, clock)
        tx_repo.add(make_tx("t1", owner_id="u1", amount=100_000, tx_date=D(2026, 9, 8)))
        assert use_case.call(DashboardFilterInput()).value.total_expense == 100_000

        tx_repo.update(make_tx("t1", owner_id="u1", amount=300_000, tx_date=D(2026, 9, 8)))
        assert use_case.call(DashboardFilterInput()).value.total_expense == 300_000

        tx_repo.delete("t1")
        assert use_case.call(DashboardFilterInput()).value.total_expense == 0

        tx_repo.add(make_tx("t2", owner_id="u2", amount=900_000, tx_date=D(2026, 9, 8)))
        session.current_user_id = "u2"
        assert use_case.call(DashboardFilterInput()).value.total_expense == 900_000


# =====================================================================
# CHỨC NĂNG 2: XUẤT BÁO CÁO CSV / PDF
# =====================================================================


class Test_Hoan_2_4_1_ValidateReportFilter:
    @pytest.mark.parametrize(
        "report_input,expected_error",
        [
            param(ReportInput(None, "2026-09-30", "csv"), "reportDateRangeRequired", id="RF01-null-from"),
            param(ReportInput("   ", "2026-09-30", "csv"), "reportDateRangeRequired", id="RF02-blank-from"),
            param(ReportInput("2026-09-01", None, "csv"), "reportDateRangeRequired", id="RF03-null-to"),
            param(ReportInput("2026-09-01", "", "csv"), "reportDateRangeRequired", id="RF04-blank-to"),
            param(ReportInput("2026-09-01", "2026-09-30", "xlsx"), "invalidReportFormat", id="RF05-invalid-format"),
            param(ReportInput("2026-09-01", "2026-09-30", None), "invalidReportFormat", id="RF06-null-format"),
            param(ReportInput("2026-02-30", "2026-09-30", "csv"), "invalidDate", id="RF07-invalid-date"),
            param(ReportInput("2026-09-20", "2026-09-10", "csv"), "reversedDateRange", id="RF08-reversed-range"),
            param(ReportInput("2026-09-01", "2026-09-30", "csv", transaction_type="transfer"), "invalidTransactionType", id="RF09-invalid-type"),
        ],
    )
    def test_validate_report_filter_invalid(self, report_input, expected_error):
        assert validate_report_filter(report_input) == Failure(expected_error)

    @pytest.mark.parametrize(
        "report_input,expected_format,expected_type,expected_cat",
        [
            param(
                ReportInput("2026-09-01", "2026-09-30", "csv"),
                ReportFormat.csv,
                None,
                None,
                id="RF10-valid-csv",
            ),
            param(
                ReportInput("2026-09-01", "2026-09-30", "pdf", transaction_type="expense", category_id="cat_food"),
                ReportFormat.pdf,
                TransactionType.expense,
                "cat_food",
                id="RF11-valid-pdf-filtered",
            ),
        ],
    )
    def test_validate_report_filter_valid(
        self, report_input, expected_format, expected_type, expected_cat
    ):
        res = validate_report_filter(report_input)
        assert isinstance(res, Success)
        assert res.value == ReportFilter(
            from_date=D(2026, 9, 1),
            to_date=D(2026, 9, 30),
            format=expected_format,
            transaction_type=expected_type,
            category_id=expected_cat,
        )


class Test_Hoan_2_4_2_EscapeCsvValue:
    @pytest.mark.parametrize(
        "value,always_quote,expected",
        [
            param("Bữa sáng", False, "Bữa sáng", id="EC01-plain"),
            param("Ăn sáng, uống cà phê", False, '"Ăn sáng, uống cà phê"', id="EC02-comma"),
            param('Ghi chú "quan trọng"', False, '"Ghi chú ""quan trọng"""', id="EC03-double-quote"),
            param("Dòng 1\nDòng 2", False, '"Dòng 1\nDòng 2"', id="EC04-newline"),
            param("  cách đầu", False, '"  cách đầu"', id="EC05-leading-space"),
            param("Ăn uống", True, '"Ăn uống"', id="EC06-always-quote"),
        ],
    )
    def test_escape_csv_value(self, value, always_quote, expected):
        assert escape_csv_value(value, always_quote=always_quote) == expected

    @pytest.mark.parametrize(
        "raw,expected_sanitized",
        [
            param("=SUM(A1:A2)", "'\t=SUM(A1:A2)", id="SC01-equals"),
            param("+1234", "'\t+1234", id="SC02-plus"),
            param("-1234", "'\t-1234", id="SC03-minus"),
            param("@cmd", "'\t@cmd", id="SC04-at"),
            param("\tcmd", "'\t\tcmd", id="SC05-tab"),
            param("Bình thường", "Bình thường", id="SC06-normal"),
        ],
    )
    def test_sanitize_csv_cell(self, raw, expected_sanitized):
        assert sanitize_csv_cell(raw) == expected_sanitized


class Test_Hoan_2_4_3_BuildPdfTableRows:
    def test_empty_rows(self):
        assert build_pdf_table_rows([]) == []

    def test_single_short_row(self):
        rows = [
            ReportRow(
                date=D(2026, 9, 1),
                type=TransactionType.expense,
                category_name="Ăn uống",
                amount=50_000,
                note="Bữa sáng",
            )
        ]
        assert build_pdf_table_rows(rows) == [
            ["01/09/2026", "Chi", "Ăn uống", "50.000 ₫", "Bữa sáng"]
        ]

    def test_long_note_splits_without_repeating_primary_columns(self):
        long_note = ("Ghi chú rất dài để kiểm tra tự động ngắt dòng trong bảng PDF. " * 3).strip()
        rows = [
            ReportRow(
                date=D(2026, 9, 5),
                type=TransactionType.income,
                category_name="Lương",
                amount=10_000_000,
                note=long_note,
            )
        ]
        built = build_pdf_table_rows(rows)
        assert len(built) >= 2
        assert built[0][:4] == ["05/09/2026", "Thu", "Lương", "10.000.000 ₫"]
        assert built[1][:4] == ["", "", "", ""]
        reconstructed_note = "".join(row[4] for row in built)
        assert reconstructed_note == long_note

    def test_multiline_note_splits_on_newlines(self):
        multiline = "Dòng 1\nDòng 2\nDòng 3\nDòng 4\nDòng 5\nDòng 6"
        rows = [
            ReportRow(
                date=D(2026, 9, 6),
                type=TransactionType.expense,
                category_name="Khác",
                amount=15_000,
                note=multiline,
            )
        ]
        built = build_pdf_table_rows(rows)
        assert len(built) == 2
        assert "".join(r[4] for r in built) == multiline


class Test_Hoan_2_3_ExportReport:
    def _build_use_case(
        self,
        tx_repo,
        cat_repo,
        artifact_repo,
        session,
        pdf_gen=None,
        csv_gen=None,
    ) -> ExportReportUseCase:
        return ExportReportUseCase(
            transactions=tx_repo,
            validator=ReportFilterValidator(cat_repo, session),
            artifacts=artifact_repo,
            generators={
                ReportFormat.csv: csv_gen or CsvReportGenerator(),
                ReportFormat.pdf: pdf_gen or PdfReportGenerator(),
            },
            session=session,
            new_id=lambda: "rep-1",
        )

    @pytest.mark.parametrize(
        "uid,report_input,expected_error",
        [
            param(None, ReportInput("2026-09-01", "2026-09-30", "csv"), "unauthenticated", id="TC01-unauthenticated"),
            param("u1", ReportInput("2026-09-20", "2026-09-10", "csv"), "reversedDateRange", id="TC02-reversed-range"),
            param("u1", ReportInput("2026-09-01", "2026-09-30", "csv", category_id="cat_foreign"), "permissionDenied", id="TC03-foreign-category"),
            param("u1", ReportInput("2026-09-01", "2026-09-30", "missing"), "invalidReportFormat", id="INV-unsupported-format"),
            param("u1", ReportInput("2026-09-01", "2026-09-30", "csv", category_id="cat_404"), "transactionCategoryNotFound", id="INV-missing-category"),
        ],
    )
    def test_rejections_before_export(
        self, tx_repo, cat_repo, artifact_repo, session, uid, report_input, expected_error
    ):
        session.current_user_id = uid
        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(report_input)
        assert res == Failure(expected_error)
        assert tx_repo.reads == 0
        assert artifact_repo.saves == 0

    def test_tc18_forged_category_adapter_rejected(
        self, tx_repo, cat_repo, artifact_repo, session
    ):
        cat_repo.unsafe_category = Category(
            id="cat_food", owner_id="u2", name="Giả mạo", type=CategoryType.expense
        )
        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(
            ReportInput("2026-09-01", "2026-09-30", "csv", category_id="cat_food")
        )
        assert res == Failure("permissionDenied")
        assert artifact_repo.saves == 0

    def test_tc04_tc06_tc08_tc09_tc10_csv_export_with_utf8_and_special_chars(
        self, tx_repo, cat_repo, artifact_repo, session
    ):
        tx_repo.add(
            make_tx(
                "t1",
                tx_type=TransactionType.expense,
                amount=50_000,
                category_id="cat_food",
                category_name="Ăn uống",
                tx_date=D(2026, 9, 1),
                note='Ăn sáng, "phở bò"',
            )
        )
        tx_repo.add(
            make_tx(
                "t2",
                tx_type=TransactionType.income,
                amount=10_000_000,
                category_id="cat_salary",
                category_name="Lương",
                tx_date=D(2026, 9, 5),
                note="=Lương tháng 9",
            )
        )
        tx_repo.add(make_tx("t3", owner_id="u2", amount=999_000, tx_date=D(2026, 9, 5)))

        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(ReportInput("2026-09-01", "2026-09-30", "csv"))
        assert isinstance(res, Success)
        artifact = res.value
        assert artifact.content.format == ReportFormat.csv
        raw_bytes = artifact.content.bytes
        assert raw_bytes.startswith(b"\xef\xbb\xbf")  # UTF-8 BOM

        decoded = raw_bytes.decode("utf-8-sig")
        parsed_rows = list(csv.reader(io.StringIO(decoded)))
        assert parsed_rows[0] == CSV_REPORT_HEADERS
        assert parsed_rows[1] == ["01/09/2026", "Chi", "Ăn uống", "50000", 'Ăn sáng, "phở bò"']
        assert parsed_rows[2] == ["05/09/2026", "Thu", "Lương", "10000000", "'\t=Lương tháng 9"]
        assert len(parsed_rows) == 3

    def test_tc07_csv_empty_has_header_only(self, tx_repo, cat_repo, artifact_repo, session):
        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(ReportInput("2026-09-01", "2026-09-30", "csv"))
        assert isinstance(res, Success)
        decoded = res.value.content.bytes.decode("utf-8-sig")
        parsed_rows = list(csv.reader(io.StringIO(decoded)))
        assert parsed_rows == [CSV_REPORT_HEADERS]

    def test_tc05_tc11_tc12_tc13_pdf_export_multipage_no_loss(
        self, tx_repo, cat_repo, artifact_repo, session
    ):
        for i in range(1, 36):
            tx_repo.add(
                make_tx(
                    f"t{i:02d}",
                    tx_type=TransactionType.expense,
                    amount=10_000 * i,
                    category_id="cat_food",
                    category_name="Ăn uống",
                    tx_date=D(2026, 9, (i % 28) + 1),
                    note=f"Giao dịch tiếng Việt số {i:02d}",
                )
            )
        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(ReportInput("2026-09-01", "2026-09-30", "pdf"))
        assert isinstance(res, Success)
        text = res.value.content.bytes.decode("utf-8")
        assert PDF_REPORT_TITLE in text
        assert "Trang 1/2" in text
        assert "Trang 2/2" in text
        for i in range(1, 36):
            assert text.count(f"Giao dịch tiếng Việt số {i:02d}") == 1

    def test_tc14_pdf_empty_shows_no_data_message(
        self, tx_repo, cat_repo, artifact_repo, session
    ):
        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        res = use_case.call(ReportInput("2026-09-01", "2026-09-30", "pdf"))
        assert isinstance(res, Success)
        text = res.value.content.bytes.decode("utf-8")
        assert PDF_REPORT_TITLE in text
        assert PDF_NO_DATA_MESSAGE in text

    def test_tc15_tc16_tc17_combined_filters_and_dashboard_consistency(
        self, tx_repo, cat_repo, artifact_repo, session, clock
    ):
        tx_repo.add(make_tx("t1", tx_type=TransactionType.expense, amount=40_000, category_id="cat_food", category_name="Ăn uống", tx_date=D(2026, 9, 2), note="Cơm"))
        tx_repo.add(make_tx("t2", tx_type=TransactionType.expense, amount=30_000, category_id="cat_move", category_name="Di chuyển", tx_date=D(2026, 9, 3), note="Xe buýt"))
        tx_repo.add(make_tx("t3", tx_type=TransactionType.income, amount=5_000_000, category_id="cat_salary", category_name="Lương", tx_date=D(2026, 9, 5), note="Lương"))
        tx_repo.add(make_tx("t4", tx_type=TransactionType.expense, amount=90_000, category_id="cat_food", category_name="Ăn uống", tx_date=D(2026, 8, 25), note="Tháng trước"))

        use_case = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)

        # TC15: Type = expense
        r_exp = use_case.call(ReportInput("2026-09-01", "2026-09-30", "csv", transaction_type="expense")).value
        rows_exp = list(csv.reader(io.StringIO(r_exp.content.bytes.decode("utf-8-sig"))))
        assert len(rows_exp) == 3  # header + t1 + t2

        # TC16: Category = cat_food
        r_food = use_case.call(ReportInput("2026-09-01", "2026-09-30", "csv", category_id="cat_food")).value
        rows_food = list(csv.reader(io.StringIO(r_food.content.bytes.decode("utf-8-sig"))))
        assert len(rows_food) == 2  # header + t1

        # TC17: Combined AND (Sep + expense + cat_food)
        r_and = use_case.call(
            ReportInput("2026-09-01", "2026-09-30", "csv", transaction_type="expense", category_id="cat_food")
        ).value
        rows_and = list(csv.reader(io.StringIO(r_and.content.bytes.decode("utf-8-sig"))))
        assert rows_and[1][3] == "40000"

        # Consistency with Dashboard for the full month
        dash = GetDashboardUseCase(tx_repo, session, clock).call(DashboardFilterInput(month=9, year=2026)).value
        r_full = use_case.call(ReportInput("2026-09-01", "2026-09-30", "csv")).value
        rows_full = list(csv.reader(io.StringIO(r_full.content.bytes.decode("utf-8-sig"))))[1:]
        csv_income = sum(int(r[3]) for r in rows_full if r[1] == "Thu")
        csv_expense = sum(int(r[3]) for r in rows_full if r[1] == "Chi")
        assert csv_income == dash.total_income
        assert csv_expense == dash.total_expense

    def test_tc19_generator_and_save_failures_do_not_succeed(
        self, tx_repo, cat_repo, artifact_repo, session
    ):
        failing_gen = FakeReportGenerator(ReportFormat.pdf, failure="reportGenerationFailure")
        use_case_gen_fail = self._build_use_case(
            tx_repo, cat_repo, artifact_repo, session, pdf_gen=failing_gen
        )
        assert use_case_gen_fail.call(ReportInput("2026-09-01", "2026-09-30", "pdf")) == Failure(
            "reportGenerationFailure"
        )
        assert artifact_repo.saves == 0

        artifact_repo.failure = "reportCreateFailure"
        use_case_save_fail = self._build_use_case(tx_repo, cat_repo, artifact_repo, session)
        assert use_case_save_fail.call(ReportInput("2026-09-01", "2026-09-30", "csv")) == Failure(
            "reportCreateFailure"
        )
        assert artifact_repo.saved == []
