"""Pydantic v2 schemas for staff dashboard, reports, exports, and admin job monitoring."""

import uuid
from datetime import datetime
from enum import StrEnum
from typing import Any, Literal

from pydantic import BaseModel, Field


class ReportType(StrEnum):
    UTILISATION = "utilisation"
    REVENUE = "revenue"
    PEAK_HOURS = "peak_hours"
    APPROVAL_TURNAROUND = "approval_turnaround"
    INTERNAL_VS_EXTERNAL = "internal_vs_external"
    TOP_RENTERS = "top_renters"
    CANCELLATIONS_AND_REFUNDS = "cancellations_and_refunds"
    DEPOSITS = "deposits"
    EXECUTIVE_SUMMARY = "executive_summary"


class ReportGroupBy(StrEnum):
    DAY = "day"
    WEEK = "week"
    MONTH = "month"
    VENUE = "venue"


class ExportFormat(StrEnum):
    PDF = "pdf"
    XLSX = "xlsx"


class KpiTile(BaseModel):
    key: str
    label: str
    value: int | float
    formatted: str
    delta_percent: float | None = None
    sparkline: list[int | float] = Field(default_factory=list)


class SlaWaitingItem(BaseModel):
    booking_id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    renter_name: str
    status: str
    needs_principal: bool
    waiting_hours: float
    sla_hours: int
    submitted_at: datetime


class ScheduleBookingItem(BaseModel):
    booking_id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    renter_name: str
    title: str
    status: str
    starts_at: datetime
    ends_at: datetime
    attendees: int
    is_internal: bool


class RecentActivityItem(BaseModel):
    id: uuid.UUID
    booking_id: uuid.UUID
    booking_reference: str
    venue_name: str
    event_type: str
    actor_name: str | None = None
    from_status: str | None = None
    to_status: str | None = None
    note: str | None = None
    created_at: datetime


class DashboardResponse(BaseModel):
    generated_at: datetime
    kpis: dict[str, KpiTile]
    waiting_longer_than_sla: list[SlaWaitingItem] = Field(default_factory=list)
    todays_schedule: list[ScheduleBookingItem] = Field(default_factory=list)
    upcoming_7_days: list[ScheduleBookingItem] = Field(default_factory=list)
    recent_activity: list[RecentActivityItem] = Field(default_factory=list)


class VenueUtilisationRow(BaseModel):
    venue_id: uuid.UUID
    venue_name: str
    booking_count: int
    booked_hours: float
    available_hours: float
    utilisation_percent: float


class HeatmapCell(BaseModel):
    weekday: int = Field(ge=0, le=6)
    weekday_label: str
    hour: int = Field(ge=0, le=23)
    booking_count: int
    booked_minutes: int


class UtilisationReportData(BaseModel):
    overall_utilisation_percent: float
    total_booked_hours: float
    total_available_hours: float
    venues: list[VenueUtilisationRow] = Field(default_factory=list)
    heatmap: list[HeatmapCell] = Field(default_factory=list)


class RevenueByVenueRow(BaseModel):
    venue_id: uuid.UUID
    venue_name: str
    booking_count: int
    gross_paise: int
    refunds_paise: int
    net_paise: int


class RevenueByAddonRow(BaseModel):
    addon_name: str
    qty: int
    total_paise: int


class RevenuePeriodRow(BaseModel):
    period: str
    gross_paise: int
    refunds_paise: int
    net_paise: int
    payment_count: int


class RevenueReportData(BaseModel):
    gross_paise: int
    refunds_paise: int
    net_paise: int
    by_venue: list[RevenueByVenueRow] = Field(default_factory=list)
    by_addon: list[RevenueByAddonRow] = Field(default_factory=list)
    by_month: list[RevenuePeriodRow] = Field(default_factory=list)
    series: list[RevenuePeriodRow] = Field(default_factory=list)


class PeakHourBucket(BaseModel):
    hour: int = Field(ge=0, le=23)
    label: str
    booking_count: int
    booked_hours: float


class PeakWeekdayBucket(BaseModel):
    weekday: int = Field(ge=0, le=6)
    label: str
    booking_count: int
    booked_hours: float


class PeakHoursReportData(BaseModel):
    peak_hour: int | None = None
    peak_hour_label: str | None = None
    peak_weekday: str | None = None
    by_hour: list[PeakHourBucket] = Field(default_factory=list)
    by_weekday: list[PeakWeekdayBucket] = Field(default_factory=list)


class TurnaroundByRoleRow(BaseModel):
    role: str
    decided_count: int
    median_hours: float
    p90_hours: float
    sla_breach_count: int


class ApprovalTurnaroundReportData(BaseModel):
    total_decided: int
    overall_median_hours: float
    overall_p90_hours: float
    by_role: list[TurnaroundByRoleRow] = Field(default_factory=list)


class RenterSegmentRow(BaseModel):
    segment: str
    booking_count: int
    booked_hours: float
    revenue_paise: int
    share_percent: float


class InternalVsExternalReportData(BaseModel):
    total_bookings: int
    segments: list[RenterSegmentRow] = Field(default_factory=list)


class TopRenterRow(BaseModel):
    user_id: uuid.UUID
    name: str
    organisation: str | None = None
    renter_type: str | None = None
    booking_count: int
    cancelled_count: int
    total_paise: int


class TopRentersReportData(BaseModel):
    renters: list[TopRenterRow] = Field(default_factory=list)


class CancellationStatusCount(BaseModel):
    status: str
    count: int
    amount_paise: int


class CancellationsAndRefundsReportData(BaseModel):
    total_bookings: int
    cancelled_count: int
    cancellation_rate_percent: float
    total_refunded_paise: int
    refunds_by_status: list[CancellationStatusCount] = Field(default_factory=list)
    top_reasons: list[dict[str, Any]] = Field(default_factory=list)


class DepositItemRow(BaseModel):
    deposit_id: uuid.UUID
    booking_id: uuid.UUID
    booking_reference: str
    venue_name: str
    renter_name: str
    amount_paise: int
    released_amount_paise: int
    status: str
    event_ends_at: datetime
    eligible_at: datetime
    is_eligible_for_release: bool


class DepositsReportData(BaseModel):
    held_paise: int
    released_paise: int
    deducted_paise: int
    held_count: int
    eligible_for_release_count: int
    items: list[DepositItemRow] = Field(default_factory=list)


class ExecutiveHeadlineNumbers(BaseModel):
    total_bookings: int
    confirmed_bookings: int
    net_revenue_paise: int
    utilisation_percent: float
    pending_principal_approvals: int
    median_turnaround_hours: float


class ExecutiveSummaryReportData(BaseModel):
    summary_paragraph: str
    numbers: ExecutiveHeadlineNumbers


class ReportFilters(BaseModel):
    from_dt: datetime
    to_dt: datetime
    venue_id: uuid.UUID | None = None
    group_by: ReportGroupBy


class ReportResponse(BaseModel):
    report_type: ReportType
    generated_at: datetime
    filters: ReportFilters
    data: dict[str, Any]


class ExportJobAcceptedResponse(BaseModel):
    job_id: str
    status: Literal["queued", "processing", "ready", "failed"]
    format: ExportFormat
    poll_url: str


class ExportJobStatusResponse(BaseModel):
    job_id: str
    report_type: str
    format: ExportFormat
    status: Literal["queued", "processing", "ready", "failed"]
    filename: str | None = None
    download_url: str | None = None
    error: str | None = None
    created_at: datetime
    completed_at: datetime | None = None


class JobDeadLetterEntry(BaseModel):
    job_id: str
    job_name: str
    error: str
    attempts: int
    failed_at: datetime
    payload: dict[str, Any] = Field(default_factory=dict)


class CronScheduleInfo(BaseModel):
    name: str
    schedule: str
    description: str


class AdminJobsResponse(BaseModel):
    metrics: dict[str, Any]
    cron_schedules: list[CronScheduleInfo] = Field(default_factory=list)
    dead_letters: list[JobDeadLetterEntry] = Field(default_factory=list)
