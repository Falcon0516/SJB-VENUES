"""UTC storage and Asia/Kolkata (IST) display time helpers + PostgreSQL tstzrange builders."""

from datetime import UTC, datetime, timedelta
from zoneinfo import ZoneInfo

from sqlalchemy.dialects.postgresql import Range

IST = ZoneInfo("Asia/Kolkata")


def utc_now() -> datetime:
    """Return current timezone-aware UTC datetime."""
    return datetime.now(UTC)


def ensure_utc(dt: datetime) -> datetime:
    """Convert naive (assumed UTC) or tz-aware datetime to UTC."""
    if dt.tzinfo is None:
        return dt.replace(tzinfo=UTC)
    return dt.astimezone(UTC)


def to_ist(dt: datetime) -> datetime:
    """Convert datetime to Asia/Kolkata."""
    return ensure_utc(dt).astimezone(IST)


def format_ist_iso(dt: datetime) -> str:
    return to_ist(dt).isoformat()


def format_ist_display(dt: datetime) -> str:
    return to_ist(dt).strftime("%d %b %Y, %I:%M %p IST")


def build_tstzrange_bounds(
    starts_at: datetime,
    ends_at: datetime,
    buffer_minutes: int = 0,
) -> tuple[datetime, datetime]:
    """Compute UTC [lower, upper) bounds with buffer minutes applied."""
    start_utc = ensure_utc(starts_at) - timedelta(minutes=buffer_minutes)
    end_utc = ensure_utc(ends_at) + timedelta(minutes=buffer_minutes)
    return start_utc, end_utc


def build_pg_tstzrange(
    starts_at: datetime,
    ends_at: datetime,
    buffer_minutes: int = 0,
) -> Range[datetime]:
    """Build a half-open [start - buffer, end + buffer) PostgreSQL tstzrange."""
    lower, upper = build_tstzrange_bounds(starts_at, ends_at, buffer_minutes=buffer_minutes)
    return Range(lower, upper, bounds="[)")


def financial_year_label(dt: datetime | None = None, fy_start_month: int = 4) -> str:
    """Return Indian financial year string like '2026-27' (starts 1 April by default)."""
    ist_dt = to_ist(dt or utc_now())
    start_year = ist_dt.year if ist_dt.month >= fy_start_month else ist_dt.year - 1
    end_short = (start_year + 1) % 100
    return f"{start_year}-{end_short:02d}"
