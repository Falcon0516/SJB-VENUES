"""Database queries for renter/staff bookings, add-ons, events, deposits, and invoices."""

import uuid

from sqlalchemy import and_, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BookingStatus
from app.core.models.auth import User
from app.core.models.bookings import Approval, Booking, BookingAddon, BookingEvent
from app.core.models.payments import Deposit, Invoice
from app.core.models.venues import Venue
from app.core.time import utc_now


async def get_booking_by_id(
    db: AsyncSession, booking_id: uuid.UUID, *, for_update: bool = False
) -> Booking | None:
    stmt = select(Booking).where(Booking.id == booking_id)
    if for_update:
        stmt = stmt.with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_renter_bookings(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    tab: str | None,
    status_filter: str | None,
    offset: int,
    limit: int,
) -> list[tuple[Booking, str, str]]:
    now = utc_now()
    stmt = (
        select(Booking, Venue.name, Venue.slug)
        .join(Venue, Venue.id == Booking.venue_id)
        .where(Booking.user_id == user_id)
    )
    if status_filter:
        stmt = stmt.where(Booking.status == status_filter)
    elif tab == "upcoming":
        stmt = stmt.where(
            Booking.status == BookingStatus.CONFIRMED.value,
            Booking.ends_at >= now,
        )
    elif tab == "pending":
        stmt = stmt.where(
            Booking.status.in_(
                [
                    BookingStatus.DRAFT.value,
                    BookingStatus.REQUESTED.value,
                    BookingStatus.UNDER_REVIEW.value,
                    BookingStatus.NEEDS_CHANGES.value,
                    BookingStatus.APPROVED.value,
                    BookingStatus.PAYMENT_PENDING.value,
                ]
            )
        )
    elif tab == "past":
        stmt = stmt.where(
            or_(
                Booking.status == BookingStatus.COMPLETED.value,
                and_(Booking.status == BookingStatus.CONFIRMED.value, Booking.ends_at < now),
            )
        )
    elif tab == "cancelled":
        stmt = stmt.where(
            Booking.status.in_(
                [
                    BookingStatus.CANCELLED.value,
                    BookingStatus.REJECTED.value,
                    BookingStatus.EXPIRED.value,
                ]
            )
        )

    stmt = stmt.order_by(Booking.created_at.desc(), Booking.id.desc()).offset(offset).limit(limit + 1)
    rows = (await db.execute(stmt)).all()
    return [(r[0], str(r[1]), str(r[2])) for r in rows]


async def get_booking_detail_parts(
    db: AsyncSession, booking_id: uuid.UUID
) -> tuple[
    Booking,
    Venue,
    User,
    list[BookingAddon],
    list[BookingEvent],
    Deposit | None,
    Invoice | None,
    list[Approval],
] | None:
    row = (
        await db.execute(
            select(Booking, Venue, User)
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .where(Booking.id == booking_id)
        )
    ).first()
    if row is None:
        return None
    booking, venue, user = row[0], row[1], row[2]
    addons = list(
        (await db.execute(select(BookingAddon).where(BookingAddon.booking_id == booking.id)))
        .scalars()
        .all()
    )
    events = list(
        (
            await db.execute(
                select(BookingEvent)
                .where(BookingEvent.booking_id == booking.id)
                .order_by(BookingEvent.created_at.asc(), BookingEvent.id.asc())
            )
        )
        .scalars()
        .all()
    )
    deposit = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    invoice = (
        await db.execute(
            select(Invoice)
            .where(Invoice.booking_id == booking.id)
            .order_by(Invoice.issued_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()
    approvals = list(
        (
            await db.execute(
                select(Approval)
                .where(Approval.booking_id == booking.id)
                .order_by(Approval.created_at.asc(), Approval.step_order.asc())
            )
        )
        .scalars()
        .all()
    )
    return booking, venue, user, addons, events, deposit, invoice, approvals
