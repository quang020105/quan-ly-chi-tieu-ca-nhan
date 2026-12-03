from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Optional

from app_logic import (
    VIETNAM_TZ,
    CalendarDate,
    Category,
    Failure,
    FinancialTransaction,
    GeneratedReport,
    ReportArtifact,
    ReportFormat,
    ReportShareOutcome,
    Success,
    DomainResult,
)


class FakeAuthSession:
    def __init__(self, uid: Optional[str] = "u1") -> None:
        self.current_user_id: Optional[str] = uid


class FakeClock:
    def __init__(self, instant_vn: Optional[datetime] = None) -> None:
        if instant_vn is None:
            self._instant = datetime(2026, 10, 8, 9, 0, tzinfo=VIETNAM_TZ)
        else:
            self._instant = instant_vn.astimezone(VIETNAM_TZ)

    @classmethod
    def from_utc(
        cls, year: int, month: int, day: int, hour: int = 0, minute: int = 0
    ) -> FakeClock:
        utc_dt = datetime(year, month, day, hour, minute, tzinfo=timezone.utc)
        return cls(utc_dt)

    def now(self) -> datetime:
        return self._instant

    def today(self) -> CalendarDate:
        return CalendarDate.from_datetime(self._instant)


class FakeCategoryRepository:
    def __init__(self, session: FakeAuthSession) -> None:
        self.session = session
        self.records: list[Category] = []
        self.calls: int = 0
        self.failure: Optional[str] = None
        self.unsafe_category: Optional[Category] = None

    def get(self, category_id: str) -> DomainResult[Category]:
        self.calls += 1
        if self.failure is not None:
            return Failure(self.failure)
        if self.unsafe_category is not None and self.unsafe_category.id == category_id:
            return Success(self.unsafe_category)
        uid = self.session.current_user_id
        if uid is None:
            return Failure("unauthenticated")
        for cat in self.records:
            if cat.id == category_id:
                if cat.owner_id != uid:
                    return Failure("permissionDenied")
                return Success(cat)
        return Failure("notFound")


class FakeTransactionRepository:
    def __init__(self) -> None:
        self.records: dict[str, FinancialTransaction] = {}
        self.reads: int = 0
        self.failure: Optional[str] = None

    def add(self, tx: FinancialTransaction) -> None:
        self.records[tx.id] = tx

    def update(self, tx: FinancialTransaction) -> None:
        self.records[tx.id] = tx

    def delete(self, tx_id: str) -> None:
        self.records.pop(tx_id, None)

    def get_all(self, owner_id: str) -> DomainResult[list[FinancialTransaction]]:
        self.reads += 1
        if self.failure is not None:
            return Failure(self.failure)
        return Success(
            [tx for tx in self.records.values() if tx.owner_id == owner_id]
        )

    def get_raw_all(self) -> DomainResult[list[FinancialTransaction]]:
        self.reads += 1
        if self.failure is not None:
            return Failure(self.failure)
        return Success(list(self.records.values()))


class FakeReportArtifactRepository:
    def __init__(self) -> None:
        self.saved: list[ReportArtifact] = []
        self.deleted: list[ReportArtifact] = []
        self.saves: int = 0
        self.failure: Optional[str] = None
        self.forced_owner_id: Optional[str] = None

    def save(
        self, owner_id: str, name: str, content: GeneratedReport
    ) -> DomainResult[ReportArtifact]:
        self.saves += 1
        if self.failure is not None:
            return Failure(self.failure)
        artifact = ReportArtifact(
            owner_id=self.forced_owner_id or owner_id,
            name=name,
            content=content,
            path=f"memory://{owner_id}/{name}",
        )
        self.saved.append(artifact)
        return Success(artifact)

    def delete(self, artifact: ReportArtifact) -> DomainResult[None]:
        self.deleted.append(artifact)
        if artifact in self.saved:
            self.saved.remove(artifact)
        return Success(None)


class FakeReportGenerator:
    def __init__(
        self,
        report_format: ReportFormat = ReportFormat.csv,
        failure: Optional[str] = None,
        empty_bytes: bool = False,
        on_generate=None,
    ) -> None:
        self.format = report_format
        self.failure = failure
        self.empty_bytes = empty_bytes
        self.on_generate = on_generate
        self.last_data = None

    def generate(self, data) -> DomainResult[GeneratedReport]:
        self.last_data = data
        if self.on_generate is not None:
            self.on_generate()
        if self.failure is not None:
            return Failure(self.failure)
        payload = b"" if self.empty_bytes else b"mock-report-bytes"
        return Success(GeneratedReport(format=self.format, bytes=payload))


class FakeReportFileActions:
    def __init__(self, outcome: ReportShareOutcome = ReportShareOutcome.shared) -> None:
        self.outcome = outcome
        self.failure: Optional[str] = None
        self.calls: int = 0

    def share(self, artifact: ReportArtifact) -> DomainResult[ReportShareOutcome]:
        self.calls += 1
        if self.failure is not None:
            return Failure(self.failure)
        return Success(self.outcome)
