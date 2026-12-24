"""Availability, operating-hours, blackout, Redis holds, calendar, and block services."""

import json
import secrets
import uuid
from datetime import UTC, date, datetime, time, timedelta
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    BlockReason,
    BookingStatus,
    ErrorCode,
    VenueStatus,
)
from app.core.errors import AppError
from app.core.events import DomainEvent, event_bus
from app.core.models.auth import User
from app.core.models.bookings import Block
from app.core.models.venues import Venue
from app.core.time import (
    IST,
    build_pg_tstzrange,
    build_tstzrange_bounds,
    ensure_utc,
    to_ist,
    utc_now,
)
from app.modules.audit import service as audit_service
from app.modules.availability import repository
from app.modules.availability.schemas import (
    AvailabilitySearchResponse,
    BlockConflictRead,
    BlockCreateRequest,
    BlockCreateResponse,
    BlockRead,
    BookedRangeRead,
    CalendarColorKey,
    CalendarEventRead,
    DayAvailabilityRead,
    DayAvailabilityStatus,
    HoldCreateRequest,
    HoldRead,
    HourlySlotRead,
    OperatingDayHoursRead,
    SlotAlternativeRead,
    SlotGranularity,
    StaffCalendarResponse,
    UnavailableVenueReason,
    VenueAvailabilityResponse,
)
from app.modules.rbac.deps import StaffContext
from app.modules.settings import service as settings_service

WEEKDAY_KEYS: tuple[str, ...] = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
WEEKDAY_ALIASES: dict[int, tuple[str, ...]] = {
    0: ("mon", "monday", "0"),
    1: ("tue", "tuesday", "1"),
    2: ("wed", "wednesday", "2"),
    3: ("thu", "thursday", "3"),
    4: ("fri", "friday", "4"),
    5: ("sat", "saturday", "5"),
    6: ("sun", "sunday", "6"),
}

HOLD_KEY_PREFIX = "avail:hold:"
VENUE_HOLDS_ZSET_PREFIX = "avail:venue_holds:"


def parse_flexible_datetime(raw: str, *, end_of_day_if_date: bool = False) -> datetime:
    """Parse an ISO date ('YYYY-MM-DD') or ISO datetime into timezone-aware UTC datetime."""
    cleaned = raw.strip()
    try:
        if len(cleaned) == 10 and "T" not in cleaned and " " not in cleaned:
            parsed_date = date.fromisoformat(cleaned)
            ist_dt = datetime.combine(
                parsed_date,
                time(23, 59, 59, 999999) if end_of_day_if_date else time(0, 0, 0),
                tzinfo=IST,
            )
            if end_of_day_if_date:
                ist_dt = datetime.combine(parsed_date + timedelta(days=1), time(0, 0), tzinfo=IST)
            return ist_dt.astimezone(UTC)
        dt = datetime.fromisoformat(cleaned.replace("Z", "+00:00"))
        return ensure_utc(dt)
    except ValueError as exc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            f"Invalid datetime/date value: '{raw}'.",
            details={"value": raw},
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        ) from exc


def _parse_hhmm(raw: str) -> time:
    if raw == "24:00":
        return time(23, 59, 59)
    parts = raw.split(":")
    return time(int(parts[0]), int(parts[1]))


def _resolve_operating_hours_map(
    venue: Venue,
    default_hours: dict[str, Any],
) -> dict[str, OperatingDayHoursRead]:
    raw_hours = venue.hours or {}
    lowered_hours = {str(k).lower(): v for k, v in raw_hours.items()}
    result: dict[str, OperatingDayHoursRead] = {}

    for weekday_idx, short_key in enumerate(WEEKDAY_KEYS):
        entry: Any = None
        for alias in WEEKDAY_ALIASES[weekday_idx]:
            if alias in lowered_hours and isinstance(lowered_hours[alias], dict):
                entry = lowered_hours[alias]
                break
        if entry is None:
            default_entry = default_hours.get(short_key)
            entry = default_entry if isinstance(default_entry, dict) else {}

        is_closed = bool(entry.get("closed", weekday_idx == 6 and not entry))
        open_str = str(entry.get("open", "08:00"))
        close_str = str(entry.get("close", "20:00"))
        result[short_key] = OperatingDayHoursRead(
            open=open_str,
            close=close_str,
            closed=is_closed,
        )
    return result


def _extract_blackout_dates(venue: Venue) -> set[date]:
    raw_hours = venue.hours or {}
    dates: set[date] = set()
    for key in ("blackout_dates", "blackouts", "closed_dates"):
        raw_list = raw_hours.get(key)
        if not isinstance(raw_list, list):
            continue
        for item in raw_list:
            date_str = item.get("date") if isinstance(item, dict) else item
            if isinstance(date_str, str):
                try:
                    dates.add(date.fromisoformat(date_str.strip()[:10]))
                except ValueError:
                    continue
    return dates


def _iter_spanned_ist_dates(starts_at: datetime, ends_at: datetime) -> list[date]:
    start_ist = to_ist(starts_at)
    end_ist = to_ist(ends_at)
    last_date = end_ist.date()
    if end_ist.time() == time(0, 0) and last_date > start_ist.date():
        last_date = last_date - timedelta(days=1)
    days: list[date] = []
    cur = start_ist.date()
    while cur <= last_date:
        days.append(cur)
        cur += timedelta(days=1)
    return days


def _validate_operating_hours_for_range(
    *,
    hours_map: dict[str, OperatingDayHoursRead],
    blackout_dates: set[date],
    starts_at: datetime,
    ends_at: datetime,
) -> None:
    start_ist = to_ist(starts_at)
    end_ist = to_ist(ends_at)
    spanned_dates = _iter_spanned_ist_dates(starts_at, ends_at)

    for day in spanned_dates:
        if day in blackout_dates:
            raise AppError(
                ErrorCode.BLACKOUT_DATE,
                f"Venue is closed on blackout date {day.isoformat()}.",
                details={"date": day.isoformat()},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )

        day_key = WEEKDAY_KEYS[day.weekday()]
        day_cfg = hours_map[day_key]
        if day_cfg.closed:
            raise AppError(
                ErrorCode.OUTSIDE_OPERATING_HOURS,
                f"Venue is closed on {day.strftime('%A')} ({day.isoformat()}).",
                details={"date": day.isoformat(), "weekday": day_key},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )

        open_t = _parse_hhmm(day_cfg.open)
        close_t = _parse_hhmm(day_cfg.close)
        if day == start_ist.date() and (
            start_ist.time() < open_t or start_ist.time() >= close_t
        ):
            raise AppError(
                ErrorCode.OUTSIDE_OPERATING_HOURS,
                f"Start time {start_ist.strftime('%H:%M')} IST is outside operating hours ({day_cfg.open}–{day_cfg.close} IST).",
                details={
                    "date": day.isoformat(),
                    "open": day_cfg.open,
                    "close": day_cfg.close,
                },
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        if (
            day == end_ist.date()
            and end_ist.time() != time(0, 0)
            and (end_ist.time() > close_t or end_ist.time() <= open_t)
        ):
            raise AppError(
                ErrorCode.OUTSIDE_OPERATING_HOURS,
                f"End time {end_ist.strftime('%H:%M')} IST is outside operating hours ({day_cfg.open}–{day_cfg.close} IST).",
                details={
                    "date": day.isoformat(),
                    "open": day_cfg.open,
                    "close": day_cfg.close,
                },
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )


async def list_active_holds(
    redis: Redis,
    venue_id: uuid.UUID,
) -> list[HoldRead]:
    zset_key = f"{VENUE_HOLDS_ZSET_PREFIX}{venue_id}"
    now_ts = utc_now().timestamp()
    await redis.zremrangebyscore(zset_key, "-inf", now_ts)
    hold_ids = await redis.zrange(zset_key, 0, -1)
    if not hold_ids:
        return []

    raw_values = await redis.mget([f"{HOLD_KEY_PREFIX}{hid}" for hid in hold_ids])
    active: list[HoldRead] = []
    stale_ids: list[str] = []
    for hid, raw in zip(hold_ids, raw_values, strict=True):
        if raw is None:
            stale_ids.append(str(hid))
            continue
        data = json.loads(raw)
        hold = HoldRead.model_validate(data)
        if ensure_utc(hold.expires_at).timestamp() <= now_ts:
            stale_ids.append(str(hid))
            continue
        active.append(hold)

    if stale_ids:
        await redis.zrem(zset_key, *stale_ids)
    return active


async def consume_user_overlapping_holds(
    redis: Redis,
    *,
    venue_id: uuid.UUID,
    user_id: uuid.UUID,
    starts_at: datetime,
    ends_at: datetime,
    buffer_minutes: int,
) -> None:
    holds = await list_active_holds(redis, venue_id)
    req_low, req_high = build_tstzrange_bounds(starts_at, ends_at, buffer_minutes=buffer_minutes)
    zset_key = f"{VENUE_HOLDS_ZSET_PREFIX}{venue_id}"
    for hold in holds:
        if hold.user_id != user_id:
            continue
        h_low, h_high = build_tstzrange_bounds(
            hold.starts_at, hold.ends_at, buffer_minutes=hold.buffer_minutes
        )
        if h_low < req_high and req_low < h_high:
            await redis.delete(f"{HOLD_KEY_PREFIX}{hold.hold_id}")
            await redis.zrem(zset_key, hold.hold_id)


async def _load_booking_rules_settings(
    db: AsyncSession,
    redis: Redis,
    venue: Venue,
) -> tuple[int, int, int, int, int, dict[str, Any]]:
    default_hours = await settings_service.get_setting_value(
        db, redis, "booking.operating_hours_default"
    )
    global_max_dur = int(
        await settings_service.get_setting_value(db, redis, "booking.max_duration_hours")
    )
    global_hold_min = int(
        await settings_service.get_setting_value(db, redis, "booking.hold_minutes")
    )
    global_lead = int(
        await settings_service.get_setting_value(db, redis, "booking.min_lead_hours")
    )
    global_advance = int(
        await settings_service.get_setting_value(db, redis, "booking.advance_window_days")
    )
    global_buf = int(
        await settings_service.get_setting_value(db, redis, "booking.default_buffer_minutes")
    )

    min_lead_hours = venue.min_lead_hours if venue.min_lead_hours is not None else global_lead
    max_advance_days = venue.max_advance_days if venue.max_advance_days is not None else global_advance
    max_duration_hours = venue.max_duration_hours or global_max_dur
    buffer_minutes = venue.buffer_minutes if venue.buffer_minutes is not None else global_buf
    return (
        min_lead_hours,
        max_advance_days,
        max_duration_hours,
        buffer_minutes,
        global_hold_min,
        default_hours if isinstance(default_hours, dict) else {},
    )


async def find_nearest_free_alternatives(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    desired_start: datetime,
    desired_end: datetime,
    exclude_booking_id: uuid.UUID | None = None,
    actor_user_id: uuid.UUID | None = None,
    max_results: int = 3,
) -> list[SlotAlternativeRead]:
    """Find up to `max_results` nearest conflict-free slots of equal duration."""
    desired_start = ensure_utc(desired_start)
    desired_end = ensure_utc(desired_end)
    duration = desired_end - desired_start
    now = utc_now()

    (
        min_lead_hours,
        max_advance_days,
        max_duration_hours,
        buffer_minutes,
        _hold_min,
        default_hours,
    ) = await _load_booking_rules_settings(db, redis, venue)
    hours_map = _resolve_operating_hours_map(venue, default_hours)
    blackout_dates = _extract_blackout_dates(venue)

    search_from = max(now + timedelta(hours=min_lead_hours), desired_start - timedelta(days=1))
    search_to = min(now + timedelta(days=max_advance_days) + duration, desired_end + timedelta(days=7))

    existing_bookings = await repository.list_overlapping_bookings(
        db,
        venue_id=venue.id,
        starts_at=search_from,
        ends_at=search_to,
        buffer_minutes=buffer_minutes,
        exclude_booking_id=exclude_booking_id,
    )
    existing_blocks = await repository.list_overlapping_blocks(
        db,
        venue_id=venue.id,
        starts_at=search_from,
        ends_at=search_to,
    )
    active_holds = await list_active_holds(redis, venue.id)

    candidate_starts: list[datetime] = []
    # Same-day shifts first, then after conflicting bookings, then subsequent 7 days
    for offset_hours in (1, -1, 2, -2, 3, -3, 4, -4, 6):
        candidate_starts.append(desired_start + timedelta(hours=offset_hours))
    for booking, _ in existing_bookings:
        candidate_starts.append(
            ensure_utc(booking.ends_at) + timedelta(minutes=booking.buffer_minutes + buffer_minutes)
        )
    for day_offset in range(1, 8):
        candidate_starts.append(desired_start + timedelta(days=day_offset))

    seen_starts: set[datetime] = set()
    alternatives: list[SlotAlternativeRead] = []
    duration_hours = duration.total_seconds() / 3600.0
    if duration_hours > max_duration_hours:
        return []

    for cand_start in candidate_starts:
        cand_start = ensure_utc(cand_start)
        if cand_start in seen_starts:
            continue
        seen_starts.add(cand_start)
        cand_end = cand_start + duration

        if cand_start < now + timedelta(hours=min_lead_hours):
            continue
        if cand_start > now + timedelta(days=max_advance_days):
            continue

        try:
            _validate_operating_hours_for_range(
                hours_map=hours_map,
                blackout_dates=blackout_dates,
                starts_at=cand_start,
                ends_at=cand_end,
            )
        except AppError:
            continue

        cand_buf_low, cand_buf_high = build_tstzrange_bounds(
            cand_start, cand_end, buffer_minutes=buffer_minutes
        )

        overlaps_booking = any(
            (ensure_utc(b.starts_at) - timedelta(minutes=b.buffer_minutes)) < cand_buf_high
            and cand_buf_low < (ensure_utc(b.ends_at) + timedelta(minutes=b.buffer_minutes))
            for b, _ in existing_bookings
        )
        if overlaps_booking:
            continue

        overlaps_block = any(
            ensure_utc(blk.range.lower) < cand_end and cand_start < ensure_utc(blk.range.upper)
            for blk in existing_blocks
            if blk.range.lower is not None and blk.range.upper is not None
        )
        if overlaps_block:
            continue

        overlaps_hold = any(
            (ensure_utc(h.starts_at) - timedelta(minutes=h.buffer_minutes)) < cand_buf_high
            and cand_buf_low < (ensure_utc(h.ends_at) + timedelta(minutes=h.buffer_minutes))
            for h in active_holds
            if actor_user_id is None or h.user_id != actor_user_id
        )
        if overlaps_hold:
            continue

        alternatives.append(SlotAlternativeRead(starts_at=cand_start, ends_at=cand_end))
        if len(alternatives) >= max_results:
            break

    return alternatives


async def validate_booking_slot(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    starts_at: datetime,
    ends_at: datetime,
    attendees: int | None = None,
    exclude_booking_id: uuid.UUID | None = None,
    actor_user_id: uuid.UUID | None = None,
    enforce_lead_and_window: bool = True,
    enforce_holds: bool = True,
    include_alternatives_on_conflict: bool = True,
) -> int:
    """Validate all venue rules, blackout/blocks, bookings, and holds. Returns effective buffer_minutes."""
    starts_utc = ensure_utc(starts_at)
    ends_utc = ensure_utc(ends_at)
    if ends_utc <= starts_utc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "ends_at must be strictly after starts_at.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    if venue.status == VenueStatus.MAINTENANCE.value:
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            "This venue is currently under maintenance and cannot accept bookings.",
            details={"venue_id": str(venue.id), "status": venue.status},
            status_code=status.HTTP_409_CONFLICT,
        )
    if venue.status != VenueStatus.ACTIVE.value:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue is not available for booking.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    (
        min_lead_hours,
        max_advance_days,
        max_duration_hours,
        buffer_minutes,
        _hold_min,
        default_hours,
    ) = await _load_booking_rules_settings(db, redis, venue)
    now = utc_now()

    if enforce_lead_and_window:
        if starts_utc < now + timedelta(hours=min_lead_hours):
            lead_label = (
                f"{min_lead_hours // 24} days"
                if min_lead_hours >= 24 and min_lead_hours % 24 == 0
                else f"{min_lead_hours} hours"
            )
            raise AppError(
                ErrorCode.LEAD_TIME_TOO_SHORT,
                f"Bookings for this venue require at least {lead_label} lead time.",
                details={
                    "min_lead_hours": min_lead_hours,
                    "earliest_bookable_at": (now + timedelta(hours=min_lead_hours)).isoformat(),
                },
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        if starts_utc > now + timedelta(days=max_advance_days):
            raise AppError(
                ErrorCode.OUTSIDE_BOOKING_WINDOW,
                f"Bookings can only be made up to {max_advance_days} days in advance.",
                details={
                    "max_advance_days": max_advance_days,
                    "advance_window_ends_at": (now + timedelta(days=max_advance_days)).isoformat(),
                },
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )

    duration_hours = (ends_utc - starts_utc).total_seconds() / 3600.0
    if duration_hours > max_duration_hours:
        raise AppError(
            ErrorCode.DURATION_EXCEEDED,
            f"Booking duration exceeds the maximum allowed {max_duration_hours} hours.",
            details={"max_duration_hours": max_duration_hours, "requested_hours": duration_hours},
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    if attendees is not None and attendees > venue.capacity:
        raise AppError(
            ErrorCode.CAPACITY_EXCEEDED,
            f"Requested attendee count ({attendees}) exceeds venue capacity ({venue.capacity}).",
            details={"capacity": venue.capacity, "attendees": attendees},
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    hours_map = _resolve_operating_hours_map(venue, default_hours)
    blackout_dates = _extract_blackout_dates(venue)
    _validate_operating_hours_for_range(
        hours_map=hours_map,
        blackout_dates=blackout_dates,
        starts_at=starts_utc,
        ends_at=ends_utc,
    )

    overlapping_blocks = await repository.list_overlapping_blocks(
        db,
        venue_id=venue.id,
        starts_at=starts_utc,
        ends_at=ends_utc,
    )
    if overlapping_blocks:
        holiday_block = next(
            (b for b in overlapping_blocks if b.reason == BlockReason.HOLIDAY.value),
            None,
        )
        if holiday_block is not None:
            raise AppError(
                ErrorCode.BLACKOUT_DATE,
                holiday_block.title or "Requested dates fall on an institutional holiday/blackout.",
                details={"block_id": str(holiday_block.id), "reason": holiday_block.reason},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        alternatives = (
            await find_nearest_free_alternatives(
                db,
                redis,
                venue=venue,
                desired_start=starts_utc,
                desired_end=ends_utc,
                exclude_booking_id=exclude_booking_id,
                actor_user_id=actor_user_id,
            )
            if include_alternatives_on_conflict
            else []
        )
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            "Requested slot conflicts with a scheduled venue block.",
            details={
                "reason": overlapping_blocks[0].reason,
                "alternatives": [a.model_dump(mode="json") for a in alternatives],
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    overlapping_bookings = await repository.list_overlapping_bookings(
        db,
        venue_id=venue.id,
        starts_at=starts_utc,
        ends_at=ends_utc,
        buffer_minutes=buffer_minutes,
        exclude_booking_id=exclude_booking_id,
    )
    if overlapping_bookings:
        alternatives = (
            await find_nearest_free_alternatives(
                db,
                redis,
                venue=venue,
                desired_start=starts_utc,
                desired_end=ends_utc,
                exclude_booking_id=exclude_booking_id,
                actor_user_id=actor_user_id,
            )
            if include_alternatives_on_conflict
            else []
        )
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            "Requested time slot (including buffer) is unavailable.",
            details={
                "alternatives": [a.model_dump(mode="json") for a in alternatives],
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    if enforce_holds:
        req_low, req_high = build_tstzrange_bounds(
            starts_utc, ends_utc, buffer_minutes=buffer_minutes
        )
        holds = await list_active_holds(redis, venue.id)
        for hold in holds:
            if actor_user_id is not None and hold.user_id == actor_user_id:
                continue
            h_low, h_high = build_tstzrange_bounds(
                hold.starts_at, hold.ends_at, buffer_minutes=hold.buffer_minutes
            )
            if h_low < req_high and req_low < h_high:
                alternatives = (
                    await find_nearest_free_alternatives(
                        db,
                        redis,
                        venue=venue,
                        desired_start=starts_utc,
                        desired_end=ends_utc,
                        exclude_booking_id=exclude_booking_id,
                        actor_user_id=actor_user_id,
                    )
                    if include_alternatives_on_conflict
                    else []
                )
                raise AppError(
                    ErrorCode.SLOT_UNAVAILABLE,
                    "This slot is currently held by another renter in checkout.",
                    details={
                        "hold_expires_at": hold.expires_at.isoformat(),
                        "alternatives": [a.model_dump(mode="json") for a in alternatives],
                    },
                    status_code=status.HTTP_409_CONFLICT,
                )

    return buffer_minutes


async def get_venue_availability(
    db: AsyncSession,
    redis: Redis,
    *,
    venue_id: uuid.UUID,
    from_at: datetime,
    to_at: datetime,
    granularity: SlotGranularity = "day",
) -> VenueAvailabilityResponse:
    from_utc = ensure_utc(from_at)
    to_utc = ensure_utc(to_at)
    if to_utc <= from_utc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "`to` must be strictly after `from`.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )
    if (to_utc - from_utc).days > 90:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Availability query window cannot exceed 90 days.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    venue = await repository.get_venue(db, venue_id, include_hidden=False)
    if venue is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    (
        min_lead_hours,
        max_advance_days,
        max_duration_hours,
        buffer_minutes,
        _hold_min,
        default_hours,
    ) = await _load_booking_rules_settings(db, redis, venue)
    hours_map = _resolve_operating_hours_map(venue, default_hours)
    blackout_dates = _extract_blackout_dates(venue)
    now = utc_now()

    bookings = await repository.list_overlapping_bookings(
        db,
        venue_id=venue.id,
        starts_at=from_utc,
        ends_at=to_utc,
        buffer_minutes=buffer_minutes,
    )
    blocks = await repository.list_overlapping_blocks(
        db,
        venue_id=venue.id,
        starts_at=from_utc,
        ends_at=to_utc,
    )
    holds = await list_active_holds(redis, venue.id)

    # Compute earliest bookable instant
    earliest_candidate = now + timedelta(hours=min_lead_hours)
    earliest_bookable_at = earliest_candidate
    for day_shift in range(0, max_advance_days + 1):
        d = to_ist(earliest_candidate + timedelta(days=day_shift)).date()
        if d in blackout_dates:
            continue
        day_cfg = hours_map[WEEKDAY_KEYS[d.weekday()]]
        if day_cfg.closed:
            continue
        open_utc = datetime.combine(d, _parse_hhmm(day_cfg.open), tzinfo=IST).astimezone(UTC)
        close_utc = datetime.combine(d, _parse_hhmm(day_cfg.close), tzinfo=IST).astimezone(UTC)
        candidate_start = max(open_utc, earliest_candidate) if day_shift == 0 else open_utc
        if candidate_start < close_utc:
            earliest_bookable_at = candidate_start
            break

    start_ist_date = to_ist(from_utc).date()
    end_ist_dt = to_ist(to_utc)
    end_ist_date = (
        end_ist_dt.date() - timedelta(days=1)
        if end_ist_dt.time() == time(0, 0) and end_ist_dt.date() > start_ist_date
        else end_ist_dt.date()
    )

    days: list[DayAvailabilityRead] = []
    cur_date = start_ist_date
    while cur_date <= end_ist_date:
        day_key = WEEKDAY_KEYS[cur_date.weekday()]
        day_cfg = hours_map[day_key]
        day_open_utc = datetime.combine(cur_date, _parse_hhmm(day_cfg.open), tzinfo=IST).astimezone(
            UTC
        )
        day_close_utc = datetime.combine(
            cur_date, _parse_hhmm(day_cfg.close), tzinfo=IST
        ).astimezone(UTC)
        day_window_start = datetime.combine(cur_date, time(0, 0), tzinfo=IST).astimezone(UTC)
        day_window_end = day_window_start + timedelta(days=1)

        day_booked_ranges: list[BookedRangeRead] = []
        covered_intervals: list[tuple[datetime, datetime]] = []
        has_holiday_block = False

        for booking, _ in bookings:
            b_start = ensure_utc(booking.starts_at)
            b_end = ensure_utc(booking.ends_at)
            blk_low = b_start - timedelta(minutes=booking.buffer_minutes)
            blk_high = b_end + timedelta(minutes=booking.buffer_minutes)
            if blk_low < day_window_end and day_window_start < blk_high:
                day_booked_ranges.append(
                    BookedRangeRead(
                        starts_at=b_start,
                        ends_at=b_end,
                        blocked_starts_at=blk_low,
                        blocked_ends_at=blk_high,
                        kind="booking",
                        label="Unavailable",
                    )
                )
                if not day_cfg.closed and blk_low < day_close_utc and day_open_utc < blk_high:
                    covered_intervals.append((max(day_open_utc, blk_low), min(day_close_utc, blk_high)))

        for blk in blocks:
            if blk.range.lower is None or blk.range.upper is None:
                continue
            r_low = ensure_utc(blk.range.lower)
            r_high = ensure_utc(blk.range.upper)
            if r_low < day_window_end and day_window_start < r_high:
                if blk.reason == BlockReason.HOLIDAY.value and r_low <= day_open_utc and r_high >= day_close_utc:
                    has_holiday_block = True
                day_booked_ranges.append(
                    BookedRangeRead(
                        starts_at=r_low,
                        ends_at=r_high,
                        blocked_starts_at=r_low,
                        blocked_ends_at=r_high,
                        kind="block",
                        label="Unavailable",
                    )
                )
                if not day_cfg.closed and r_low < day_close_utc and day_open_utc < r_high:
                    covered_intervals.append((max(day_open_utc, r_low), min(day_close_utc, r_high)))

        for hold in holds:
            h_start = ensure_utc(hold.starts_at)
            h_end = ensure_utc(hold.ends_at)
            h_low = h_start - timedelta(minutes=hold.buffer_minutes)
            h_high = h_end + timedelta(minutes=hold.buffer_minutes)
            if h_low < day_window_end and day_window_start < h_high:
                day_booked_ranges.append(
                    BookedRangeRead(
                        starts_at=h_start,
                        ends_at=h_end,
                        blocked_starts_at=h_low,
                        blocked_ends_at=h_high,
                        kind="hold",
                        label="Unavailable",
                    )
                )
                if not day_cfg.closed and h_low < day_close_utc and day_open_utc < h_high:
                    covered_intervals.append((max(day_open_utc, h_low), min(day_close_utc, h_high)))

        day_booked_ranges.sort(key=lambda r: r.blocked_starts_at)

        day_status: DayAvailabilityStatus
        if venue.status == VenueStatus.MAINTENANCE.value:
            day_status = "full"
        elif cur_date in blackout_dates or has_holiday_block:
            day_status = "blackout"
        elif day_cfg.closed:
            day_status = "closed"
        elif not covered_intervals:
            day_status = "free"
        else:
            covered_intervals.sort()
            merged: list[tuple[datetime, datetime]] = []
            for iv_start, iv_end in covered_intervals:
                if merged and iv_start <= merged[-1][1]:
                    merged[-1] = (merged[-1][0], max(merged[-1][1], iv_end))
                else:
                    merged.append((iv_start, iv_end))
            covered_seconds = sum((e - s).total_seconds() for s, e in merged)
            total_open_seconds = max(1.0, (day_close_utc - day_open_utc).total_seconds())
            day_status = "full" if covered_seconds >= total_open_seconds - 1 else "partial"

        hourly_slots: list[HourlySlotRead] = []
        if granularity == "hour" and day_close_utc > day_open_utc:
            slot_cursor = day_open_utc
            while slot_cursor < day_close_utc:
                slot_end = min(slot_cursor + timedelta(hours=1), day_close_utc)
                if day_status == "blackout":
                    slot_status: str = "blackout"
                elif day_status == "closed":
                    slot_status = "closed"
                else:
                    req_low = slot_cursor - timedelta(minutes=buffer_minutes)
                    req_high = slot_end + timedelta(minutes=buffer_minutes)
                    is_busy = any(
                        (
                            (r.blocked_starts_at < req_high and req_low < r.blocked_ends_at)
                            if r.kind in {"booking", "hold"}
                            else (r.starts_at < slot_end and slot_cursor < r.ends_at)
                        )
                        for r in day_booked_ranges
                    )
                    slot_status = "unavailable" if is_busy else "free"
                hourly_slots.append(
                    HourlySlotRead(
                        starts_at=slot_cursor,
                        ends_at=slot_end,
                        status=slot_status,
                    )
                )
                slot_cursor = slot_end

        days.append(
            DayAvailabilityRead(
                date=cur_date.isoformat(),
                status=day_status,
                operating_hours=day_cfg,
                booked_ranges=day_booked_ranges,
                hourly_slots=hourly_slots,
            )
        )
        cur_date += timedelta(days=1)

    return VenueAvailabilityResponse(
        venue_id=venue.id,
        granularity=granularity,
        buffer_minutes=buffer_minutes,
        min_lead_hours=min_lead_hours,
        max_advance_days=max_advance_days,
        max_duration_hours=max_duration_hours,
        earliest_bookable_at=earliest_bookable_at,
        advance_window_ends_at=now + timedelta(days=max_advance_days),
        operating_hours=hours_map,
        blackout_dates=sorted(d.isoformat() for d in blackout_dates),
        days=days,
    )


async def search_available_venues(
    db: AsyncSession,
    redis: Redis,
    *,
    starts_at: datetime,
    ends_at: datetime,
    venue_ids: list[uuid.UUID] | None = None,
    attendees: int | None = None,
) -> AvailabilitySearchResponse:
    starts_utc = ensure_utc(starts_at)
    ends_utc = ensure_utc(ends_at)
    if ends_utc <= starts_utc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "ends_at must be strictly after starts_at.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    venues = await repository.list_venues_for_search(db, venue_ids=venue_ids)
    available_ids: list[uuid.UUID] = []
    unavailable: list[UnavailableVenueReason] = []

    for venue in venues:
        try:
            await validate_booking_slot(
                db,
                redis,
                venue=venue,
                starts_at=starts_utc,
                ends_at=ends_utc,
                attendees=attendees,
                enforce_lead_and_window=True,
                enforce_holds=True,
                include_alternatives_on_conflict=False,
            )
            available_ids.append(venue.id)
        except AppError as exc:
            unavailable.append(
                UnavailableVenueReason(
                    venue_id=venue.id,
                    code=exc.code,
                    reason=exc.message,
                )
            )

    return AvailabilitySearchResponse(
        starts_at=starts_utc,
        ends_at=ends_utc,
        available_venue_ids=available_ids,
        unavailable=unavailable,
    )


async def place_hold(
    db: AsyncSession,
    redis: Redis,
    *,
    user: User,
    payload: HoldCreateRequest,
) -> HoldRead:
    venue = await repository.get_venue(db, payload.venue_id, include_hidden=False)
    if venue is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    buffer_minutes = await validate_booking_slot(
        db,
        redis,
        venue=venue,
        starts_at=payload.starts_at,
        ends_at=payload.ends_at,
        actor_user_id=user.id,
        enforce_lead_and_window=True,
        enforce_holds=True,
    )

    hold_minutes = int(await settings_service.get_setting_value(db, redis, "booking.hold_minutes"))
    ttl_seconds = max(60, hold_minutes * 60)
    now = utc_now()
    expires_at = now + timedelta(seconds=ttl_seconds)
    hold_id = secrets.token_urlsafe(18)

    hold = HoldRead(
        hold_id=hold_id,
        venue_id=venue.id,
        user_id=user.id,
        starts_at=ensure_utc(payload.starts_at),
        ends_at=ensure_utc(payload.ends_at),
        buffer_minutes=buffer_minutes,
        expires_at=expires_at,
    )

    # Clear user's prior overlapping hold for the same venue so refreshing checkout never self-blocks
    await consume_user_overlapping_holds(
        redis,
        venue_id=venue.id,
        user_id=user.id,
        starts_at=hold.starts_at,
        ends_at=hold.ends_at,
        buffer_minutes=buffer_minutes,
    )
    await redis.set(
        f"{HOLD_KEY_PREFIX}{hold_id}",
        hold.model_dump_json(),
        ex=ttl_seconds,
    )
    await redis.zadd(
        f"{VENUE_HOLDS_ZSET_PREFIX}{venue.id}",
        {hold_id: expires_at.timestamp()},
    )
    return hold


async def release_hold(
    redis: Redis,
    *,
    user: User,
    hold_id: str,
) -> None:
    raw = await redis.get(f"{HOLD_KEY_PREFIX}{hold_id}")
    if raw is None:
        return
    hold = HoldRead.model_validate_json(raw)
    if hold.user_id != user.id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Cannot release another user's hold.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    await redis.delete(f"{HOLD_KEY_PREFIX}{hold_id}")
    await redis.zrem(f"{VENUE_HOLDS_ZSET_PREFIX}{hold.venue_id}", hold_id)


def _booking_color_key(booking: Any) -> CalendarColorKey:
    if booking.is_internal:
        return "internal"
    if booking.status == BookingStatus.CONFIRMED.value:
        return "confirmed"
    return "pending_hold"


def _block_color_key(reason: str) -> CalendarColorKey:
    if reason in {BlockReason.PRIORITY_RESERVATION.value, BlockReason.INSTITUTE.value}:
        return "institute_priority"
    return "maintenance"


async def get_staff_calendar(
    db: AsyncSession,
    *,
    staff: StaffContext,
    from_at: datetime,
    to_at: datetime,
    requested_venue_ids: list[uuid.UUID] | None = None,
) -> StaffCalendarResponse:
    from_utc = ensure_utc(from_at)
    to_utc = ensure_utc(to_at)
    if to_utc <= from_utc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "`to` must be strictly after `from`.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    effective_venues: list[uuid.UUID] | None = requested_venue_ids
    if staff.assigned_venue_ids is not None:
        if requested_venue_ids:
            for vid in requested_venue_ids:
                staff.assert_venue_access(vid)
            effective_venues = requested_venue_ids
        else:
            effective_venues = staff.assigned_venue_ids

    booking_rows = await repository.list_calendar_bookings(
        db,
        venue_ids=effective_venues,
        from_at=from_utc,
        to_at=to_utc,
    )
    block_rows = await repository.list_calendar_blocks(
        db,
        venue_ids=effective_venues,
        from_at=from_utc,
        to_at=to_utc,
    )

    events: list[CalendarEventRead] = []
    for booking, venue_name, renter_name in booking_rows:
        b_start = ensure_utc(booking.starts_at)
        b_end = ensure_utc(booking.ends_at)
        title = str(
            (booking.event_details or {}).get("title")
            or ("Internal Event" if booking.is_internal else f"Booking {booking.reference}")
        )
        events.append(
            CalendarEventRead(
                id=booking.id,
                kind="booking",
                venue_id=booking.venue_id,
                venue_name=venue_name,
                starts_at=b_start,
                ends_at=b_end,
                blocked_starts_at=b_start - timedelta(minutes=booking.buffer_minutes),
                blocked_ends_at=b_end + timedelta(minutes=booking.buffer_minutes),
                color_key=_booking_color_key(booking),
                title=title,
                reference=booking.reference,
                status=booking.status,
                renter_name=renter_name,
                needs_principal=booking.needs_principal,
            )
        )

    for blk, venue_name in block_rows:
        if blk.range.lower is None or blk.range.upper is None:
            continue
        r_low = ensure_utc(blk.range.lower)
        r_high = ensure_utc(blk.range.upper)
        events.append(
            CalendarEventRead(
                id=blk.id,
                kind="block",
                venue_id=blk.venue_id,
                venue_name=venue_name,
                starts_at=r_low,
                ends_at=r_high,
                blocked_starts_at=r_low,
                blocked_ends_at=r_high,
                color_key=_block_color_key(blk.reason),
                title=blk.title or blk.reason.replace("_", " ").title(),
                reason=blk.reason,
            )
        )

    events.sort(key=lambda e: (e.starts_at, e.venue_name))
    return StaffCalendarResponse(from_at=from_utc, to_at=to_utc, events=events)


def _block_to_read(blk: Block) -> BlockRead:
    assert blk.range.lower is not None and blk.range.upper is not None
    return BlockRead(
        id=blk.id,
        venue_id=blk.venue_id,
        starts_at=ensure_utc(blk.range.lower),
        ends_at=ensure_utc(blk.range.upper),
        reason=blk.reason,
        title=blk.title,
        notes=blk.notes,
        created_by=blk.created_by,
        is_active=blk.is_active,
        created_at=blk.created_at,
    )


async def create_blocks(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: BlockCreateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> BlockCreateResponse:
    staff.assert_venue_access(payload.venue_id)
    venue = await repository.get_venue(db, payload.venue_id, include_hidden=True)
    if venue is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    base_start = ensure_utc(payload.starts_at)
    base_end = ensure_utc(payload.ends_at)
    windows = [
        (base_start + timedelta(weeks=i), base_end + timedelta(weeks=i))
        for i in range(payload.recurring_weekly_count)
    ]

    conflicts_by_id: dict[uuid.UUID, BlockConflictRead] = {}
    for w_start, w_end in windows:
        overlaps = await repository.list_overlapping_bookings(
            db,
            venue_id=venue.id,
            starts_at=w_start,
            ends_at=w_end,
            buffer_minutes=0,
            with_renter=True,
        )
        for booking, renter_name in overlaps:
            if booking.id not in conflicts_by_id:
                conflicts_by_id[booking.id] = BlockConflictRead(
                    booking_id=booking.id,
                    reference=booking.reference,
                    starts_at=ensure_utc(booking.starts_at),
                    ends_at=ensure_utc(booking.ends_at),
                    status=booking.status,
                    user_id=booking.user_id,
                    renter_name=renter_name,
                    options=["reschedule", "cancel_with_full_refund", "notify_renter"],
                )

    conflicts = list(conflicts_by_id.values())
    if conflicts and not payload.allow_conflicts:
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            f"Block overlaps {len(conflicts)} existing active booking(s).",
            details={"conflicts": [c.model_dump(mode="json") for c in conflicts]},
            status_code=status.HTTP_409_CONFLICT,
        )

    created_blocks: list[Block] = []
    try:
        async with db.begin_nested():
            for w_start, w_end in windows:
                blk = Block(
                    venue_id=venue.id,
                    range=build_pg_tstzrange(w_start, w_end, buffer_minutes=0),
                    reason=payload.reason.value,
                    title=payload.title,
                    notes=payload.notes,
                    created_by=staff.user.id,
                    is_active=True,
                )
                db.add(blk)
                created_blocks.append(blk)
            await db.flush()
    except IntegrityError as exc:
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            "Requested block overlaps an existing active block on this venue.",
            details={"venue_id": str(venue.id)},
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    for blk in created_blocks:
        await audit_service.log(
            db,
            staff.user,
            "block.create",
            "block",
            blk.id,
            after={
                "venue_id": str(blk.venue_id),
                "reason": blk.reason,
                "title": blk.title,
                "starts_at": str(blk.range.lower),
                "ends_at": str(blk.range.upper),
            },
            ip=ip,
            request_id=request_id,
        )

    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="calendar.block_created",
            payload={
                "venue_id": str(venue.id),
                "block_ids": [str(b.id) for b in created_blocks],
                "reason": payload.reason.value,
            },
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )

    return BlockCreateResponse(
        blocks=[_block_to_read(b) for b in created_blocks],
        conflicts=conflicts,
    )


async def list_staff_blocks(
    db: AsyncSession,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID | None = None,
    from_at: datetime | None = None,
    to_at: datetime | None = None,
) -> list[BlockRead]:
    if venue_id is not None:
        staff.assert_venue_access(venue_id)
        venue_ids: list[uuid.UUID] | None = [venue_id]
    else:
        venue_ids = staff.assigned_venue_ids
    rows = await repository.list_blocks(
        db,
        venue_ids=venue_ids,
        from_at=from_at,
        to_at=to_at,
        active_only=True,
    )
    return [_block_to_read(b) for b in rows]


async def delete_block(
    db: AsyncSession,
    *,
    staff: StaffContext,
    block_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> None:
    blk = await repository.get_block_by_id(db, block_id)
    if blk is None or not blk.is_active:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Block not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    staff.assert_venue_access(blk.venue_id)
    blk.is_active = False
    await audit_service.log(
        db,
        staff.user,
        "block.delete",
        "block",
        blk.id,
        before={"is_active": True, "reason": blk.reason},
        after={"is_active": False},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="calendar.block_deleted",
            payload={"block_id": str(blk.id), "venue_id": str(blk.venue_id)},
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
