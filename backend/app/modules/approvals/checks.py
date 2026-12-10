"""Automatic staff verification checks (blueprint F-B3)."""

from datetime import timedelta

from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    BlockReason,
    BookingStatus,
    DocumentStatus,
    RenterType,
)
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.content import Document
from app.core.models.venues import Addon, Venue
from app.core.time import ensure_utc, utc_now
from app.modules.approvals.schemas import AutomaticCheckRead
from app.modules.availability import repository as avail_repo
from app.modules.availability import service as avail_service


async def run_automatic_checks(
    db: AsyncSession,
    redis: Redis,
    *,
    booking: Booking,
    venue: Venue,
    renter: User,
) -> list[AutomaticCheckRead]:
    """Run all 9 automatic staff checks and return plain-English explanations."""
    checks: list[AutomaticCheckRead] = []
    starts_utc = ensure_utc(booking.starts_at)
    ends_utc = ensure_utc(booking.ends_at)

    # 1. time_conflict
    overlapping_bookings = await avail_repo.list_overlapping_bookings(
        db,
        venue_id=venue.id,
        starts_at=starts_utc,
        ends_at=ends_utc,
        buffer_minutes=booking.buffer_minutes,
        exclude_booking_id=booking.id,
    )
    overlapping_blocks = [
        b
        for b in await avail_repo.list_overlapping_blocks(
            db, venue_id=venue.id, starts_at=starts_utc, ends_at=ends_utc
        )
        if b.reason != BlockReason.HOLIDAY.value
    ]
    if overlapping_bookings or overlapping_blocks:
        checks.append(
            AutomaticCheckRead(
                key="time_conflict",
                status="fail",
                title="Time conflict",
                explanation=f"Conflicts with {len(overlapping_bookings)} booking(s) and {len(overlapping_blocks)} block(s).",
                detail={
                    "booking_conflicts": [b.reference for b, _ in overlapping_bookings],
                    "block_conflicts": [str(b.id) for b in overlapping_blocks],
                },
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="time_conflict",
                status="pass",
                title="Time conflict",
                explanation="No overlapping bookings or venue blocks in this slot (including buffers).",
            )
        )

    # 2. capacity_vs_attendance
    if booking.attendees > venue.capacity:
        checks.append(
            AutomaticCheckRead(
                key="capacity_vs_attendance",
                status="fail",
                title="Capacity vs attendance",
                explanation=f"Expected {booking.attendees} attendees exceeds venue capacity of {venue.capacity}.",
                detail={"attendees": booking.attendees, "capacity": venue.capacity},
            )
        )
    elif venue.capacity > 0 and booking.attendees >= int(venue.capacity * 0.85):
        pct = round((booking.attendees / venue.capacity) * 100)
        checks.append(
            AutomaticCheckRead(
                key="capacity_vs_attendance",
                status="warn",
                title="Capacity vs attendance",
                explanation=f"Attendance ({booking.attendees}) is {pct}% of venue capacity ({venue.capacity}).",
                detail={"attendees": booking.attendees, "capacity": venue.capacity, "percent": pct},
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="capacity_vs_attendance",
                status="pass",
                title="Capacity vs attendance",
                explanation=f"{booking.attendees} attendees fits comfortably within {venue.capacity} capacity.",
                detail={"attendees": booking.attendees, "capacity": venue.capacity},
            )
        )

    # 3 & 4 & 6: operating hours, advance window, blackout date
    (
        min_lead_hours,
        max_advance_days,
        max_duration_hours,
        _buf,
        _hold,
        default_hours,
    ) = await avail_service._load_booking_rules_settings(db, redis, venue)
    hours_map = avail_service._resolve_operating_hours_map(venue, default_hours)
    blackout_dates = avail_service._extract_blackout_dates(venue)

    # 3. within_operating_hours
    hours_ok = True
    hours_msg = "Event schedule fits within configured venue operating hours."
    try:
        avail_service._validate_operating_hours_for_range(
            hours_map=hours_map,
            blackout_dates=set(),  # checked separately in blackout_date
            starts_at=starts_utc,
            ends_at=ends_utc,
        )
    except AppError as exc:
        hours_ok = False
        hours_msg = exc.message
    checks.append(
        AutomaticCheckRead(
            key="within_operating_hours",
            status="pass" if hours_ok else "fail",
            title="Within operating hours",
            explanation=hours_msg,
        )
    )

    # 4. advance_window_ok
    ref_time = ensure_utc(booking.submitted_at or booking.created_at or utc_now())
    lead_hours_actual = (starts_utc - ref_time).total_seconds() / 3600.0
    advance_days_actual = (starts_utc - ref_time).total_seconds() / 86400.0
    duration_hours_actual = (ends_utc - starts_utc).total_seconds() / 3600.0
    if lead_hours_actual < min_lead_hours:
        checks.append(
            AutomaticCheckRead(
                key="advance_window_ok",
                status="fail",
                title="Advance window & lead time",
                explanation=f"Submitted only {lead_hours_actual:.1f}h ahead (minimum {min_lead_hours}h required).",
            )
        )
    elif advance_days_actual > max_advance_days or duration_hours_actual > max_duration_hours:
        checks.append(
            AutomaticCheckRead(
                key="advance_window_ok",
                status="fail",
                title="Advance window & lead time",
                explanation="Exceeds configured advance booking window or maximum duration.",
            )
        )
    elif lead_hours_actual < max(48, min_lead_hours):
        checks.append(
            AutomaticCheckRead(
                key="advance_window_ok",
                status="warn",
                title="Advance window & lead time",
                explanation=f"Short notice: event starts in {lead_hours_actual:.1f} hours from submission.",
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="advance_window_ok",
                status="pass",
                title="Advance window & lead time",
                explanation=f"Booked {advance_days_actual:.1f} days ahead (within {max_advance_days}-day window).",
            )
        )

    # 5. documents_complete
    doc_rows = list(
        (
            await db.execute(
                select(Document).where(
                    (Document.booking_id == booking.id) | (Document.user_id == renter.id)
                )
            )
        )
        .scalars()
        .all()
    )
    rejected_docs = [d for d in doc_rows if d.status == DocumentStatus.REJECTED.value]
    verified_docs = [d for d in doc_rows if d.status == DocumentStatus.VERIFIED.value]
    if rejected_docs:
        checks.append(
            AutomaticCheckRead(
                key="documents_complete",
                status="fail",
                title="Documents complete",
                explanation=f"{len(rejected_docs)} uploaded document(s) were rejected and need replacement.",
            )
        )
    elif not doc_rows and booking.renter_type == RenterType.EXTERNAL_ORGANISATION.value:
        checks.append(
            AutomaticCheckRead(
                key="documents_complete",
                status="warn",
                title="Documents complete",
                explanation="No organisation letter or ID document uploaded yet.",
            )
        )
    elif verified_docs:
        checks.append(
            AutomaticCheckRead(
                key="documents_complete",
                status="pass",
                title="Documents complete",
                explanation=f"{len(verified_docs)} verified document(s) on file.",
            )
        )
    elif doc_rows:
        checks.append(
            AutomaticCheckRead(
                key="documents_complete",
                status="warn",
                title="Documents complete",
                explanation=f"{len(doc_rows)} document(s) uploaded and awaiting verification.",
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="documents_complete",
                status="pass",
                title="Documents complete",
                explanation="No additional documents required for this request.",
            )
        )

    # 6. blackout_date
    spanned = avail_service._iter_spanned_ist_dates(starts_utc, ends_utc)
    hit_blackouts = [d.isoformat() for d in spanned if d in blackout_dates]
    holiday_blocks = [
        b
        for b in await avail_repo.list_overlapping_blocks(
            db, venue_id=venue.id, starts_at=starts_utc, ends_at=ends_utc
        )
        if b.reason == BlockReason.HOLIDAY.value
    ]
    if hit_blackouts or holiday_blocks:
        checks.append(
            AutomaticCheckRead(
                key="blackout_date",
                status="fail",
                title="Blackout date check",
                explanation="Requested dates overlap configured blackout or holiday dates.",
                detail={"dates": hit_blackouts},
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="blackout_date",
                status="pass",
                title="Blackout date check",
                explanation="No blackout dates or institute holidays conflict with these dates.",
            )
        )

    # 7. addon_stock_ok
    addon_rows = (
        await db.execute(
            select(BookingAddon, Addon)
            .join(Addon, Addon.id == BookingAddon.addon_id)
            .where(BookingAddon.booking_id == booking.id)
        )
    ).all()
    if not addon_rows:
        checks.append(
            AutomaticCheckRead(
                key="addon_stock_ok",
                status="pass",
                title="Add-on stock",
                explanation="No optional add-ons requested.",
            )
        )
    else:
        shortages = [
            f"{addon.name} (remaining {addon.stock})"
            for _ba, addon in addon_rows
            if addon.stock is not None and addon.stock < 0
        ]
        inactive = [addon.name for _ba, addon in addon_rows if not addon.is_active]
        if shortages or inactive:
            checks.append(
                AutomaticCheckRead(
                    key="addon_stock_ok",
                    status="fail",
                    title="Add-on stock",
                    explanation=f"Stock or availability issue for: {', '.join(shortages + inactive)}.",
                )
            )
        else:
            checks.append(
                AutomaticCheckRead(
                    key="addon_stock_ok",
                    status="pass",
                    title="Add-on stock",
                    explanation=f"All {len(addon_rows)} requested add-on(s) reserved within available stock.",
                )
            )

    # 8. renter_verified
    if renter.is_blocked:
        checks.append(
            AutomaticCheckRead(
                key="renter_verified",
                status="fail",
                title="Renter verification",
                explanation="This renter account is currently blocked.",
            )
        )
    elif not renter.is_verified:
        checks.append(
            AutomaticCheckRead(
                key="renter_verified",
                status="warn",
                title="Renter verification",
                explanation="Renter account verification is still pending.",
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="renter_verified",
                status="pass",
                title="Renter verification",
                explanation="Renter identity and contact details are verified.",
            )
        )

    # 9. repeat_renter_history
    past_bookings = list(
        (
            await db.execute(
                select(Booking).where(
                    Booking.user_id == renter.id,
                    Booking.id != booking.id,
                    Booking.created_at <= booking.created_at + timedelta(seconds=1),
                )
            )
        )
        .scalars()
        .all()
    )
    completed = sum(1 for b in past_bookings if b.status == BookingStatus.COMPLETED.value)
    cancelled = sum(1 for b in past_bookings if b.status == BookingStatus.CANCELLED.value)
    rejected = sum(1 for b in past_bookings if b.status == BookingStatus.REJECTED.value)
    if not past_bookings:
        checks.append(
            AutomaticCheckRead(
                key="repeat_renter_history",
                status="warn",
                title="Renter history",
                explanation="First-time renter with no prior SJB Venue Hub bookings.",
                detail={"total": 0, "completed": 0, "cancelled": 0, "rejected": 0},
            )
        )
    elif rejected > 0 or cancelled >= 3:
        checks.append(
            AutomaticCheckRead(
                key="repeat_renter_history",
                status="warn",
                title="Renter history",
                explanation=f"{len(past_bookings)} prior booking(s): {completed} completed, {cancelled} cancelled, {rejected} rejected.",
                detail={
                    "total": len(past_bookings),
                    "completed": completed,
                    "cancelled": cancelled,
                    "rejected": rejected,
                },
            )
        )
    else:
        checks.append(
            AutomaticCheckRead(
                key="repeat_renter_history",
                status="pass",
                title="Renter history",
                explanation=f"Trusted repeat renter: {completed} completed of {len(past_bookings)} prior booking(s).",
                detail={
                    "total": len(past_bookings),
                    "completed": completed,
                    "cancelled": cancelled,
                    "rejected": rejected,
                },
            )
        )

    return checks
