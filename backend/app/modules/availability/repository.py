"""Database queries for venues, overlapping bookings, blocks, and calendar data."""

import uuid
from datetime import datetime

from sqlalchemy import Select, and_, select
from sqlalchemy.dialects.postgresql import Range
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import SLOT_BLOCKING_BOOKING_STATUSES, VenueStatus
from app.core.models.auth import User
from app.core.models.bookings import Block, Booking
from app.core.models.venues import Venue
from app.core.time import build_pg_tstzrange

BLOCKING_STATUS_VALUES: tuple[str, ...] = tuple(s.value for s in SLOT_BLOCKING_BOOKING_STATUSES)


async def get_venue(
    db: AsyncSession,
    venue_id: uuid.UUID,
    *,
    include_hidden: bool = False,
) -> Venue | None:
    stmt: Select[tuple[Venue]] = select(Venue).where(
        Venue.id == venue_id,
        Venue.archived_at.is_(None),
    )
    if not include_hidden:
        stmt = stmt.where(Venue.status != VenueStatus.HIDDEN.value)
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_venues_for_search(
    db: AsyncSession,
    *,
    venue_ids: list[uuid.UUID] | None = None,
) -> list[Venue]:
    stmt = (
        select(Venue)
        .where(Venue.archived_at.is_(None), Venue.status == VenueStatus.ACTIVE.value)
        .order_by(Venue.sort_order.asc(), Venue.name.asc())
    )
    if venue_ids:
        stmt = stmt.where(Venue.id.in_(venue_ids))
    return list((await db.execute(stmt)).scalars().all())


async def list_overlapping_bookings(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID,
    starts_at: datetime,
    ends_at: datetime,
    buffer_minutes: int = 0,
    exclude_booking_id: uuid.UUID | None = None,
    with_renter: bool = False,
) -> list[tuple[Booking, str | None]]:
    pg_range: Range[datetime] = build_pg_tstzrange(
        starts_at, ends_at, buffer_minutes=buffer_minutes
    )
    conditions = [
        Booking.venue_id == venue_id,
        Booking.status.in_(BLOCKING_STATUS_VALUES),
        Booking.blocked_during.op("&&")(pg_range),
    ]
    if exclude_booking_id is not None:
        conditions.append(Booking.id != exclude_booking_id)

    if with_renter:
        stmt = (
            select(Booking, User.name)
            .outerjoin(User, User.id == Booking.user_id)
            .where(and_(*conditions))
            .order_by(Booking.starts_at.asc())
        )
        rows = (await db.execute(stmt)).all()
        return [(row[0], row[1]) for row in rows]

    booking_stmt = (
        select(Booking).where(and_(*conditions)).order_by(Booking.starts_at.asc())
    )
    bookings = list((await db.execute(booking_stmt)).scalars().all())
    return [(b, None) for b in bookings]


async def list_overlapping_blocks(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID,
    starts_at: datetime,
    ends_at: datetime,
) -> list[Block]:
    pg_range = build_pg_tstzrange(starts_at, ends_at, buffer_minutes=0)
    stmt = (
        select(Block)
        .where(
            Block.venue_id == venue_id,
            Block.is_active.is_(True),
            Block.range.op("&&")(pg_range),
        )
        .order_by(Block.created_at.asc())
    )
    return list((await db.execute(stmt)).scalars().all())


async def list_calendar_bookings(
    db: AsyncSession,
    *,
    venue_ids: list[uuid.UUID] | None,
    from_at: datetime,
    to_at: datetime,
) -> list[tuple[Booking, str, str]]:
    pg_range = build_pg_tstzrange(from_at, to_at, buffer_minutes=0)
    stmt = (
        select(Booking, Venue.name, User.name)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .where(
            Booking.status.in_(BLOCKING_STATUS_VALUES),
            Booking.blocked_during.op("&&")(pg_range),
        )
        .order_by(Booking.starts_at.asc())
    )
    if venue_ids is not None:
        stmt = stmt.where(Booking.venue_id.in_(venue_ids))
    rows = (await db.execute(stmt)).all()
    return [(row[0], str(row[1]), str(row[2])) for row in rows]


async def list_calendar_blocks(
    db: AsyncSession,
    *,
    venue_ids: list[uuid.UUID] | None,
    from_at: datetime,
    to_at: datetime,
    active_only: bool = True,
) -> list[tuple[Block, str]]:
    pg_range = build_pg_tstzrange(from_at, to_at, buffer_minutes=0)
    stmt = (
        select(Block, Venue.name)
        .join(Venue, Venue.id == Block.venue_id)
        .where(Block.range.op("&&")(pg_range))
        .order_by(Block.created_at.asc())
    )
    if active_only:
        stmt = stmt.where(Block.is_active.is_(True))
    if venue_ids is not None:
        stmt = stmt.where(Block.venue_id.in_(venue_ids))
    rows = (await db.execute(stmt)).all()
    return [(row[0], str(row[1])) for row in rows]


async def get_block_by_id(db: AsyncSession, block_id: uuid.UUID) -> Block | None:
    stmt = select(Block).where(Block.id == block_id)
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_blocks(
    db: AsyncSession,
    *,
    venue_ids: list[uuid.UUID] | None = None,
    from_at: datetime | None = None,
    to_at: datetime | None = None,
    active_only: bool = True,
) -> list[Block]:
    stmt = select(Block).order_by(Block.created_at.desc())
    if active_only:
        stmt = stmt.where(Block.is_active.is_(True))
    if venue_ids is not None:
        stmt = stmt.where(Block.venue_id.in_(venue_ids))
    if from_at is not None and to_at is not None:
        stmt = stmt.where(Block.range.op("&&")(build_pg_tstzrange(from_at, to_at, 0)))
    return list((await db.execute(stmt)).scalars().all())
