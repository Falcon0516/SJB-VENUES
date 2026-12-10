"""Database queries for payments, refunds, deposits, bookings, and webhook idempotency."""

import uuid
from datetime import datetime, timedelta

from sqlalchemy import and_, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BookingStatus, DepositStatus, PaymentStatus, RefundStatus
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.payments import Deposit, Payment, Refund
from app.core.models.system import IdempotencyKey
from app.core.models.venues import Addon, Venue


async def get_booking_by_id(
    db: AsyncSession, booking_id: uuid.UUID, *, for_update: bool = False
) -> Booking | None:
    stmt = select(Booking).where(Booking.id == booking_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_venue_by_id(db: AsyncSession, venue_id: uuid.UUID) -> Venue | None:
    return (await db.execute(select(Venue).where(Venue.id == venue_id))).scalar_one_or_none()


async def get_payment_by_id(
    db: AsyncSession, payment_id: uuid.UUID, *, for_update: bool = False
) -> Payment | None:
    stmt = select(Payment).where(Payment.id == payment_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_payment_by_order_id(
    db: AsyncSession, order_id: str, *, for_update: bool = False
) -> Payment | None:
    stmt = select(Payment).where(Payment.razorpay_order_id == order_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_latest_captured_payment_for_booking(
    db: AsyncSession, booking_id: uuid.UUID
) -> Payment | None:
    return (
        await db.execute(
            select(Payment)
            .where(
                Payment.booking_id == booking_id,
                Payment.status.in_(
                    [
                        PaymentStatus.CAPTURED.value,
                        PaymentStatus.PARTIALLY_REFUNDED.value,
                    ]
                ),
            )
            .order_by(Payment.captured_at.desc(), Payment.created_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()


async def sum_captured_paise_for_booking(db: AsyncSession, booking_id: uuid.UUID) -> int:
    val = (
        await db.execute(
            select(func.coalesce(func.sum(Payment.amount_paise), 0)).where(
                Payment.booking_id == booking_id,
                Payment.status.in_(
                    [
                        PaymentStatus.CAPTURED.value,
                        PaymentStatus.PARTIALLY_REFUNDED.value,
                        PaymentStatus.REFUNDED.value,
                    ]
                ),
            )
        )
    ).scalar_one()
    return int(val or 0)


async def list_refunds_for_payment(db: AsyncSession, payment_id: uuid.UUID) -> list[Refund]:
    return list(
        (
            await db.execute(
                select(Refund)
                .where(Refund.payment_id == payment_id)
                .order_by(Refund.created_at.desc())
            )
        )
        .scalars()
        .all()
    )


async def sum_non_failed_refunds(db: AsyncSession, payment_id: uuid.UUID) -> int:
    val = (
        await db.execute(
            select(func.coalesce(func.sum(Refund.amount_paise), 0)).where(
                Refund.payment_id == payment_id,
                Refund.status != RefundStatus.FAILED.value,
            )
        )
    ).scalar_one()
    return int(val or 0)


async def sum_processed_refunds(db: AsyncSession, payment_id: uuid.UUID) -> int:
    val = (
        await db.execute(
            select(func.coalesce(func.sum(Refund.amount_paise), 0)).where(
                Refund.payment_id == payment_id,
                Refund.status == RefundStatus.PROCESSED.value,
            )
        )
    ).scalar_one()
    return int(val or 0)


async def get_refund_by_provider_id(
    db: AsyncSession, razorpay_refund_id: str, *, for_update: bool = False
) -> Refund | None:
    stmt = select(Refund).where(Refund.razorpay_refund_id == razorpay_refund_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_user_payments(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    cursor_created_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[tuple[Payment, Booking, Venue, Deposit | None]]:
    stmt = (
        select(Payment, Booking, Venue, Deposit)
        .join(Booking, Booking.id == Payment.booking_id)
        .join(Venue, Venue.id == Booking.venue_id)
        .outerjoin(Deposit, Deposit.booking_id == Booking.id)
        .where(Booking.user_id == user_id)
    )
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                Payment.created_at < cursor_created_at,
                and_(Payment.created_at == cursor_created_at, Payment.id < cursor_id),
            )
        )
    stmt = stmt.order_by(Payment.created_at.desc(), Payment.id.desc()).limit(limit + 1)
    return [(row[0], row[1], row[2], row[3]) for row in (await db.execute(stmt)).all()]


async def list_staff_payments(
    db: AsyncSession,
    *,
    payment_status: str | None = None,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    booking_id: uuid.UUID | None = None,
    cursor_created_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[Payment]:
    stmt = select(Payment)
    if payment_status:
        stmt = stmt.where(Payment.status == payment_status)
    if from_dt is not None:
        stmt = stmt.where(Payment.created_at >= from_dt)
    if to_dt is not None:
        stmt = stmt.where(Payment.created_at <= to_dt)
    if booking_id is not None:
        stmt = stmt.where(Payment.booking_id == booking_id)
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                Payment.created_at < cursor_created_at,
                and_(Payment.created_at == cursor_created_at, Payment.id < cursor_id),
            )
        )
    stmt = stmt.order_by(Payment.created_at.desc(), Payment.id.desc()).limit(limit + 1)
    return list((await db.execute(stmt)).scalars().all())


async def list_payments_in_window(
    db: AsyncSession, *, start_utc: datetime, end_utc: datetime
) -> list[tuple[Payment, Booking]]:
    stmt = (
        select(Payment, Booking)
        .join(Booking, Booking.id == Payment.booking_id)
        .where(Payment.created_at >= start_utc, Payment.created_at < end_utc)
        .order_by(Payment.created_at.asc())
    )
    return [(row[0], row[1]) for row in (await db.execute(stmt)).all()]


async def get_deposit_by_id(
    db: AsyncSession, deposit_id: uuid.UUID, *, for_update: bool = False
) -> Deposit | None:
    stmt = select(Deposit).where(Deposit.id == deposit_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_deposit_by_booking_id(
    db: AsyncSession, booking_id: uuid.UUID
) -> Deposit | None:
    return (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking_id))
    ).scalar_one_or_none()


async def list_due_deposits(
    db: AsyncSession,
    *,
    now: datetime,
    release_after_hours: int,
    include_all_held: bool = False,
    cursor_created_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[tuple[Deposit, Booking, Venue, User]]:
    cutoff = now - timedelta(hours=release_after_hours)
    stmt = (
        select(Deposit, Booking, Venue, User)
        .join(Booking, Booking.id == Deposit.booking_id)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .where(Deposit.status == DepositStatus.HELD.value)
    )
    if not include_all_held:
        stmt = stmt.where(
            or_(
                Booking.ends_at <= cutoff,
                Booking.status == BookingStatus.CANCELLED.value,
            )
        )
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                Deposit.created_at < cursor_created_at,
                and_(Deposit.created_at == cursor_created_at, Deposit.id < cursor_id),
            )
        )
    stmt = stmt.order_by(Booking.ends_at.asc(), Deposit.id.asc()).limit(limit + 1)
    return [(row[0], row[1], row[2], row[3]) for row in (await db.execute(stmt)).all()]


async def commit_booking_addon_stock(db: AsyncSession, booking_id: uuid.UUID) -> list[uuid.UUID]:
    """Decrement Addon.stock safely once for a booking's BookingAddon rows."""
    booking_addons = list(
        (
            await db.execute(
                select(BookingAddon).where(BookingAddon.booking_id == booking_id)
            )
        )
        .scalars()
        .all()
    )
    if not booking_addons:
        return []
    addon_ids = [ba.addon_id for ba in booking_addons]
    addons = {
        a.id: a
        for a in (
            await db.execute(select(Addon).where(Addon.id.in_(addon_ids)).with_for_update())
        )
        .scalars()
        .all()
    }
    committed: list[uuid.UUID] = []
    for ba in booking_addons:
        addon = addons.get(ba.addon_id)
        if addon is not None and addon.stock is not None:
            addon.stock = max(0, addon.stock - ba.qty)
            committed.append(addon.id)
    return committed


async def try_claim_webhook_event(
    db: AsyncSession,
    *,
    event_key: str,
    request_hash: str,
    now: datetime,
) -> bool:
    """Atomically claim a webhook event key in idempotency_keys inside a savepoint."""
    try:
        async with db.begin_nested():
            db.add(
                IdempotencyKey(
                    key=event_key,
                    user_id=None,
                    method="POST",
                    path="/webhooks/razorpay",
                    request_hash=request_hash,
                    status_code=200,
                    response_body={"claimed": True},
                    expires_at=now + timedelta(days=30),
                    created_at=now,
                )
            )
            await db.flush()
        return True
    except IntegrityError:
        return False
