"""Idempotent, concurrency-safe ARQ background jobs for booking lifecycle, reminders, and SLA nudges."""

import json
import uuid
from datetime import datetime, timedelta
from typing import Any

from arq import cron
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import get_settings
from app.core.database import get_session_factory
from app.core.enums import (
    BookingEventType,
    BookingStatus,
    DepositStatus,
    NotificationDeliveryStatus,
    NotificationEvent,
)
from app.core.events import DomainEvent, event_bus
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingEvent
from app.core.models.content import NotificationLog
from app.core.models.payments import Deposit
from app.core.models.venues import Venue
from app.core.redis import get_redis_client
from app.core.time import ensure_utc, utc_now
from app.modules.audit import service as audit_service
from app.modules.bookings import pricing_bridge
from app.modules.bookings.state_machine import (
    BookingTrigger,
    TransitionContext,
    assert_transition,
)
from app.modules.notifications import service as notification_service
from app.modules.settings import service as settings_service

logger = get_logger(__name__)


async def _expire_booking(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    booking: Booking,
    trigger: BookingTrigger,
    reason: str,
    notification_event: NotificationEvent,
) -> None:
    from_status = BookingStatus(booking.status)
    assert_transition(
        TransitionContext(
            from_status=from_status,
            to_status=BookingStatus.EXPIRED,
            actor="system",
            trigger=trigger,
        )
    )
    booking.status = BookingStatus.EXPIRED.value
    booking.version += 1
    await pricing_bridge.restock_booking_addons(db, booking.id)

    dep = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    if dep is not None and dep.status == DepositStatus.HELD.value:
        dep.status = DepositStatus.RELEASED.value
        dep.released_amount_paise = 0
        dep.released_at = utc_now()

    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=None,
            type=BookingEventType.EXPIRED.value,
            from_status=from_status.value,
            to_status=BookingStatus.EXPIRED.value,
            note=reason,
        )
    )
    await audit_service.log(
        db,
        None,
        "booking.expire",
        "booking",
        booking.id,
        actor_role="system",
        before={"status": from_status.value},
        after={"status": BookingStatus.EXPIRED.value, "reason": reason},
    )
    renter = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one_or_none()
    if renter is not None:
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=notification_event,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Booking {booking.reference} expired",
            body=f"Your booking {booking.reference} expired: {reason}",
        )


async def run_expire_holds(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Expire instant `payment_pending` bookings whose hold_expires_at has passed."""
    ref_now = ensure_utc(now or utc_now())
    hold_minutes = 15
    if redis is not None:
        try:
            hold_minutes = int(
                await settings_service.get_setting_value(db, redis, "booking.hold_minutes")
            )
        except Exception:
            hold_minutes = 15

    fallback_cutoff = ref_now - timedelta(minutes=hold_minutes)
    stmt = (
        select(Booking)
        .where(
            Booking.status == BookingStatus.PAYMENT_PENDING.value,
            (
                (Booking.hold_expires_at.is_not(None) & (Booking.hold_expires_at <= ref_now))
                | (Booking.hold_expires_at.is_(None) & (Booking.created_at <= fallback_cutoff))
            ),
        )
        .with_for_update(skip_locked=True)
    )
    bookings = list((await db.execute(stmt)).scalars().all())
    for booking in bookings:
        await _expire_booking(
            db,
            redis,
            adapters,
            booking=booking,
            trigger=BookingTrigger.EXPIRE_HOLD,
            reason="Instant booking checkout hold expired before payment completion.",
            notification_event=NotificationEvent.HOLD_EXPIRING,
        )
    if bookings:
        await db.commit()
        for b in bookings:
            await event_bus.publish(
                DomainEvent(
                    name="booking.expired",
                    payload={"booking_id": str(b.id), "reason": "hold_expired"},
                    publish_realtime=True,
                )
            )
    return len(bookings)


async def run_expire_payment_deadlines(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Expire `approved` bookings whose payment_deadline has passed."""
    ref_now = ensure_utc(now or utc_now())
    stmt = (
        select(Booking)
        .where(
            Booking.status == BookingStatus.APPROVED.value,
            Booking.payment_deadline.is_not(None),
            Booking.payment_deadline <= ref_now,
        )
        .with_for_update(skip_locked=True)
    )
    bookings = list((await db.execute(stmt)).scalars().all())
    for booking in bookings:
        await _expire_booking(
            db,
            redis,
            adapters,
            booking=booking,
            trigger=BookingTrigger.EXPIRE_PAYMENT_DEADLINE,
            reason="Payment deadline elapsed after approval.",
            notification_event=NotificationEvent.CANCELLED,
        )
    if bookings:
        await db.commit()
        for b in bookings:
            await event_bus.publish(
                DomainEvent(
                    name="booking.expired",
                    payload={"booking_id": str(b.id), "reason": "payment_deadline_passed"},
                    publish_realtime=True,
                )
            )
    return len(bookings)


async def run_expire_stale_requests(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Expire pending approval requests exceeding policy `auto_expire_hours`."""
    ref_now = ensure_utc(now or utc_now())
    stmt = (
        select(Booking)
        .where(
            Booking.status.in_(
                [
                    BookingStatus.REQUESTED.value,
                    BookingStatus.UNDER_REVIEW.value,
                    BookingStatus.NEEDS_CHANGES.value,
                ]
            )
        )
        .with_for_update(skip_locked=True)
    )
    candidates = list((await db.execute(stmt)).scalars().all())
    expired_bookings: list[Booking] = []
    for booking in candidates:
        snap = booking.approval_policy_snapshot or {}
        auto_expire_hours = int(snap.get("auto_expire_hours", 120))
        submitted_ref = ensure_utc(booking.submitted_at or booking.created_at)
        if submitted_ref <= ref_now - timedelta(hours=auto_expire_hours):
            await _expire_booking(
                db,
                redis,
                adapters,
                booking=booking,
                trigger=BookingTrigger.EXPIRE_STALE,
                reason=f"No final action taken within {auto_expire_hours} hours.",
                notification_event=NotificationEvent.CANCELLED,
            )
            expired_bookings.append(booking)
    if expired_bookings:
        await db.commit()
        for b in expired_bookings:
            await event_bus.publish(
                DomainEvent(
                    name="booking.expired",
                    payload={"booking_id": str(b.id), "reason": "auto_expire_hours"},
                    publish_realtime=True,
                )
            )
    return len(expired_bookings)


async def run_complete_bookings(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Transition `confirmed` bookings past ends_at to `completed` and queue review/deposit eligibility."""
    ref_now = ensure_utc(now or utc_now())
    stmt = (
        select(Booking)
        .where(
            Booking.status == BookingStatus.CONFIRMED.value,
            Booking.ends_at <= ref_now,
        )
        .with_for_update(skip_locked=True)
    )
    bookings = list((await db.execute(stmt)).scalars().all())
    release_after_hours = 72
    if redis is not None:
        try:
            dep_cfg = await settings_service.get_setting_value(db, redis, "deposit.policy")
            release_after_hours = int(dep_cfg.get("release_after_hours", 72))
        except Exception:
            release_after_hours = 72

    completed_ids: list[tuple[Booking, datetime]] = []
    for booking in bookings:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.CONFIRMED,
                to_status=BookingStatus.COMPLETED,
                actor="system",
                trigger=BookingTrigger.COMPLETE,
            )
        )
        booking.status = BookingStatus.COMPLETED.value
        booking.version += 1
        eligible_at = ensure_utc(booking.ends_at) + timedelta(hours=release_after_hours)
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=None,
                type=BookingEventType.COMPLETED.value,
                from_status=BookingStatus.CONFIRMED.value,
                to_status=BookingStatus.COMPLETED.value,
                note="Event completed.",
                metadata_json={"deposit_release_eligible_at": eligible_at.isoformat()},
            )
        )
        await audit_service.log(
            db,
            None,
            "booking.complete",
            "booking",
            booking.id,
            actor_role="system",
            before={"status": BookingStatus.CONFIRMED.value},
            after={"status": BookingStatus.COMPLETED.value},
        )
        if not booking.is_internal:
            renter = (
                await db.execute(select(User).where(User.id == booking.user_id))
            ).scalar_one_or_none()
            if renter is not None:
                await pricing_bridge.enqueue_booking_notification(
                    db,
                    adapters,
                    redis,
                    user_id=renter.id,
                    booking_id=booking.id,
                    event=NotificationEvent.POST_EVENT_REVIEW,
                    recipient_email=renter.email,
                    recipient_phone=renter.phone,
                    subject=f"How was your event at SJB Venue Hub ({booking.reference})?",
                    body=f"Thank you for hosting {booking.reference}. Please share a review of your experience.",
                )
        completed_ids.append((booking, eligible_at))

    if completed_ids:
        await db.commit()
        for b, eligible_at in completed_ids:
            await event_bus.publish(
                DomainEvent(
                    name="booking.completed",
                    payload={
                        "booking_id": str(b.id),
                        "deposit_release_eligible_at": eligible_at.isoformat(),
                    },
                    publish_realtime=True,
                )
            )
    return len(completed_ids)


async def run_reminders(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Send idempotent 24h and 2h pre-event reminders for confirmed external bookings."""
    ref_now = ensure_utc(now or utc_now())
    horizon = ref_now + timedelta(hours=24)
    stmt = (
        select(Booking)
        .where(
            Booking.status == BookingStatus.CONFIRMED.value,
            Booking.is_internal.is_(False),
            Booking.starts_at > ref_now,
            Booking.starts_at <= horizon,
        )
        .with_for_update(skip_locked=True)
    )
    bookings = list((await db.execute(stmt)).scalars().all())
    sent_count = 0

    for booking in bookings:
        hours_left = (ensure_utc(booking.starts_at) - ref_now).total_seconds() / 3600.0
        target_event = (
            NotificationEvent.REMINDER_2H
            if hours_left <= 2.0
            else NotificationEvent.REMINDER_24H
        )
        already_sent = (
            await db.execute(
                select(NotificationLog.id)
                .where(
                    NotificationLog.booking_id == booking.id,
                    NotificationLog.event == target_event.value,
                )
                .limit(1)
            )
        ).scalar_one_or_none()
        if already_sent is not None:
            continue

        renter = (
            await db.execute(select(User).where(User.id == booking.user_id))
        ).scalar_one_or_none()
        if renter is None:
            continue

        window_label = "2 hours" if target_event == NotificationEvent.REMINDER_2H else "24 hours"
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=target_event,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Reminder: booking {booking.reference} starts within {window_label}",
            body=f"Your confirmed event ({booking.reference}) starts at {booking.starts_at.isoformat()}.",
        )
        sent_count += 1

    if sent_count > 0:
        await db.commit()
    return sent_count


async def run_sla_nudges(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    now: datetime | None = None,
) -> int:
    """Send idempotent SLA nudge notifications to staff for requests waiting past `sla_hours`."""
    ref_now = ensure_utc(now or utc_now())
    stmt = (
        select(Booking)
        .where(
            Booking.status.in_(
                [BookingStatus.REQUESTED.value, BookingStatus.UNDER_REVIEW.value]
            )
        )
        .with_for_update(skip_locked=True)
    )
    bookings = list((await db.execute(stmt)).scalars().all())
    nudged = 0

    for booking in bookings:
        snap = booking.approval_policy_snapshot or {}
        sla_hours = int(snap.get("sla_hours", 48))
        submitted_ref = ensure_utc(booking.submitted_at or booking.created_at)
        if submitted_ref > ref_now - timedelta(hours=sla_hours):
            continue

        recent_nudge = (
            await db.execute(
                select(NotificationLog.id)
                .where(
                    NotificationLog.booking_id == booking.id,
                    NotificationLog.event == NotificationEvent.REQUEST_WAITING_TOO_LONG.value,
                    NotificationLog.created_at >= ref_now - timedelta(hours=24),
                )
                .limit(1)
            )
        ).scalar_one_or_none()
        if recent_nudge is not None:
            continue

        target_email = "principal@sjbit.local" if booking.needs_principal else "admin@sjbit.local"
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=None,
            booking_id=booking.id,
            event=NotificationEvent.REQUEST_WAITING_TOO_LONG,
            recipient_email=target_email,
            subject=f"SLA alert: {booking.reference} waiting over {sla_hours}h",
            body=f"Booking request {booking.reference} has exceeded the {sla_hours}-hour review SLA.",
        )
        nudged += 1

    if nudged > 0:
        await db.commit()
    return nudged


async def run_deliver_delayed_notification(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    cancel_token_id: str,
) -> bool:
    """Deliver a deferred decision notification if it was not cancelled during the 6s undo window."""
    if await redis.get(f"{pricing_bridge.NOTIF_CANCELLED_PREFIX}{cancel_token_id}"):
        return False

    raw = await redis.getdel(f"{pricing_bridge.NOTIF_PENDING_PREFIX}{cancel_token_id}")
    if raw is None:
        return False

    data = json.loads(raw)
    log_row: NotificationLog | None = None
    if data.get("log_id"):
        try:
            log_id = uuid.UUID(str(data["log_id"]))
            log_row = (
                await db.execute(select(NotificationLog).where(NotificationLog.id == log_id))
            ).scalar_one_or_none()
        except ValueError:
            log_row = None

    if log_row is not None and log_row.status == NotificationDeliveryStatus.SKIPPED.value:
        return False

    await redis.set(f"{pricing_bridge.NOTIF_DELIVERED_PREFIX}{cancel_token_id}", "1", ex=300)

    event_val = str(data.get("event") or NotificationEvent.APPROVED_PAY_NOW.value)
    user_id = uuid.UUID(str(data["user_id"])) if data.get("user_id") else None
    booking_id = uuid.UUID(str(data["booking_id"])) if data.get("booking_id") else None
    venue_id = uuid.UUID(str(data["venue_id"])) if data.get("venue_id") else None
    target_roles = data.get("target_roles") if isinstance(data.get("target_roles"), list) else None
    context = (
        dict(data["context"])
        if isinstance(data.get("context"), dict)
        else {
            "subject": str(data.get("subject", "Booking update")),
            "body": str(data.get("body", "")),
            "reason": str(data.get("body", "")),
        }
    )

    delivered = False
    logs: list[NotificationLog] = []
    try:
        logs = await notification_service.dispatch_event(
            db,
            redis,
            adapters,
            event=event_val,
            user_id=user_id,
            booking_id=booking_id,
            venue_id=venue_id,
            target_roles=target_roles,
            context=context,
        )
        if logs:
            delivered = True
    except Exception:
        logger.exception("delayed_dispatch_event_failed", cancel_token_id=cancel_token_id)

    if booking_id is not None:
        booking = (
            await db.execute(select(Booking).where(Booking.id == booking_id))
        ).scalar_one_or_none()
        if booking is not None:
            venue = (
                await db.execute(select(Venue).where(Venue.id == booking.venue_id))
            ).scalar_one_or_none()
            renter = (
                await db.execute(select(User).where(User.id == booking.user_id))
            ).scalar_one_or_none()
            if venue is not None:
                status_label = str(
                    data.get("hod_status_label")
                    or {
                        NotificationEvent.APPROVED_PAY_NOW.value: "Approved",
                        NotificationEvent.REJECTED.value: "Rejected",
                        NotificationEvent.CANCELLED.value: "Cancelled",
                        NotificationEvent.NEEDS_CHANGES.value: "Changes Requested",
                    }.get(event_val, event_val.replace("_", " ").title())
                )
                try:
                    await notification_service.dispatch_hod_sms_alert(
                        db,
                        adapters,
                        redis,
                        get_settings(),
                        booking=booking,
                        venue=venue,
                        renter=renter,
                        event=event_val,
                        status_label=status_label,
                    )
                except Exception:
                    logger.warning("delayed_hod_sms_failed", cancel_token_id=cancel_token_id)

    if not logs:
        recipient_email = data.get("recipient_email")
        subject = str(data.get("subject", "Booking update"))
        body = str(data.get("body", ""))
        if recipient_email:
            try:
                res = await adapters.email.send_email(
                    to=str(recipient_email),
                    subject=subject,
                    body_text=body,
                )
                if log_row is not None:
                    log_row.status = NotificationDeliveryStatus.SENT.value
                    log_row.provider_message_id = res.message_id
                    log_row.sent_at = utc_now()
                delivered = True
            except Exception as exc:
                if log_row is not None:
                    log_row.status = NotificationDeliveryStatus.FAILED.value
                    log_row.error_message = str(exc)
    elif log_row is not None:
        log_row.status = NotificationDeliveryStatus.SENT.value
        log_row.provider_message_id = next(
            (item.provider_message_id for item in logs if item.provider_message_id),
            f"dispatched:{cancel_token_id}",
        )
        log_row.sent_at = utc_now()

    await db.commit()
    return delivered


# --- ARQ Worker Wrappers ---


async def expire_holds(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_expire_holds(db, redis, adapters)


async def expire_payment_deadlines(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_expire_payment_deadlines(db, redis, adapters)


async def expire_stale_requests(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_expire_stale_requests(db, redis, adapters)


async def complete_bookings(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_complete_bookings(db, redis, adapters)


async def reminders(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_reminders(db, redis, adapters)


async def sla_nudges(ctx: dict[Any, Any]) -> int:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_sla_nudges(db, redis, adapters)


async def deliver_delayed_booking_notification(
    ctx: dict[Any, Any], cancel_token_id: str
) -> bool:
    _ = ctx
    adapters = get_adapters()
    redis = get_redis_client()
    async with get_session_factory()() as db:
        return await run_deliver_delayed_notification(db, redis, adapters, cancel_token_id)


BOOKING_JOB_FUNCTIONS = [
    expire_holds,
    expire_payment_deadlines,
    expire_stale_requests,
    complete_bookings,
    reminders,
    sla_nudges,
    deliver_delayed_booking_notification,
]

BOOKING_CRON_JOBS = [
    cron(expire_holds, minute=None),
    cron(expire_payment_deadlines, minute={0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55}),
    cron(expire_stale_requests, minute={0, 15, 30, 45}),
    cron(complete_bookings, minute={0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55}),
    cron(reminders, minute={0, 15, 30, 45}),
    cron(sla_nudges, minute={0, 30}),
]
