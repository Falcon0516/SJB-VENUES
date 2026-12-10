"""Database queries for facilities, add-ons, venue assignments, and reserved add-on quantities."""

import uuid
from datetime import datetime

from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import SLOT_BLOCKING_BOOKING_STATUSES
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.content import CmsBlock
from app.core.models.venues import Addon, Facility, Venue, VenueAddon, VenueFacility

ADDON_ORDER_CMS_KEY = "_catalog:addon_order"


async def list_facilities(db: AsyncSession, *, include_archived: bool = False) -> list[Facility]:
    stmt = select(Facility)
    if not include_archived:
        stmt = stmt.where(Facility.archived_at.is_(None))
    stmt = stmt.order_by(Facility.sort_order.asc(), Facility.name.asc())
    return list((await db.execute(stmt)).scalars().all())


async def get_facility_by_id(
    db: AsyncSession, facility_id: uuid.UUID, *, include_archived: bool = False
) -> Facility | None:
    stmt = select(Facility).where(Facility.id == facility_id)
    if not include_archived:
        stmt = stmt.where(Facility.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def count_facility_references(db: AsyncSession, facility_id: uuid.UUID) -> int:
    venue_ids = (
        await db.execute(
            select(VenueFacility.venue_id).where(VenueFacility.facility_id == facility_id)
        )
    ).scalars().all()
    if not venue_ids:
        return 0
    booking_refs = int(
        (
            await db.execute(
                select(func.count(Booking.id)).where(Booking.venue_id.in_(list(venue_ids)))
            )
        ).scalar_one()
        or 0
    )
    return booking_refs if booking_refs > 0 else len(venue_ids)


async def list_addons(
    db: AsyncSession,
    *,
    active_only: bool = False,
    include_archived: bool = False,
) -> list[Addon]:
    stmt = select(Addon)
    if not include_archived:
        stmt = stmt.where(Addon.archived_at.is_(None))
    if active_only:
        stmt = stmt.where(Addon.is_active.is_(True))
    stmt = stmt.order_by(Addon.name.asc())
    return list((await db.execute(stmt)).scalars().all())


async def get_addon_order(db: AsyncSession) -> list[str]:
    stmt = select(CmsBlock).where(
        CmsBlock.key == ADDON_ORDER_CMS_KEY,
        CmsBlock.locale == "en",
        CmsBlock.version == 1,
    )
    row = (await db.execute(stmt)).scalar_one_or_none()
    if row is None or not isinstance(row.content, dict):
        return []
    ids = row.content.get("ids")
    return [str(x) for x in ids] if isinstance(ids, list) else []


async def save_addon_order(
    db: AsyncSession, ids: list[uuid.UUID], actor_id: uuid.UUID | None
) -> None:
    stmt = select(CmsBlock).where(
        CmsBlock.key == ADDON_ORDER_CMS_KEY,
        CmsBlock.locale == "en",
        CmsBlock.version == 1,
    )
    row = (await db.execute(stmt)).scalar_one_or_none()
    payload = {"ids": [str(i) for i in ids]}
    if row is None:
        db.add(
            CmsBlock(
                key=ADDON_ORDER_CMS_KEY,
                locale="en",
                version=1,
                status="published",
                content=payload,
                updated_by=actor_id,
            )
        )
    else:
        row.content = payload
        row.updated_by = actor_id
    await db.flush()


async def get_addon_by_id(
    db: AsyncSession, addon_id: uuid.UUID, *, include_archived: bool = False
) -> Addon | None:
    stmt = select(Addon).where(Addon.id == addon_id)
    if not include_archived:
        stmt = stmt.where(Addon.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def count_addon_booking_references(db: AsyncSession, addon_id: uuid.UUID) -> int:
    stmt = select(func.count(BookingAddon.id)).where(BookingAddon.addon_id == addon_id)
    return int((await db.execute(stmt)).scalar_one() or 0)


async def get_venue_by_id(db: AsyncSession, venue_id: uuid.UUID) -> Venue | None:
    stmt = select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_venue_addons(
    db: AsyncSession, venue_id: uuid.UUID, *, active_only: bool = True
) -> list[tuple[Addon, VenueAddon]]:
    stmt = (
        select(Addon, VenueAddon)
        .join(VenueAddon, VenueAddon.addon_id == Addon.id)
        .where(VenueAddon.venue_id == venue_id, Addon.archived_at.is_(None))
    )
    if active_only:
        stmt = stmt.where(Addon.is_active.is_(True))
    stmt = stmt.order_by(Addon.name.asc())
    return [(addon, va) for addon, va in (await db.execute(stmt)).all()]


async def list_venue_facilities(db: AsyncSession, venue_id: uuid.UUID) -> list[tuple[Facility, VenueFacility]]:
    stmt = (
        select(Facility, VenueFacility)
        .join(VenueFacility, VenueFacility.facility_id == Facility.id)
        .where(VenueFacility.venue_id == venue_id, Facility.archived_at.is_(None))
        .order_by(Facility.sort_order.asc(), Facility.name.asc())
    )
    return [(fac, vf) for fac, vf in (await db.execute(stmt)).all()]


async def replace_venue_facilities(
    db: AsyncSession, venue_id: uuid.UUID, items: list[tuple[uuid.UUID, str | None]]
) -> None:
    await db.execute(delete(VenueFacility).where(VenueFacility.venue_id == venue_id))
    for fac_id, notes in items:
        db.add(VenueFacility(venue_id=venue_id, facility_id=fac_id, notes=notes))
    await db.flush()


async def replace_venue_addons(
    db: AsyncSession,
    venue_id: uuid.UUID,
    items: list[tuple[uuid.UUID, int | None, int | None, bool]],
) -> None:
    await db.execute(delete(VenueAddon).where(VenueAddon.venue_id == venue_id))
    for addon_id, price_override, max_qty_override, is_included in items:
        db.add(
            VenueAddon(
                venue_id=venue_id,
                addon_id=addon_id,
                price_override_paise=price_override,
                max_qty_override=max_qty_override,
                is_included=is_included,
            )
        )
    await db.flush()


async def get_reserved_addon_quantities(
    db: AsyncSession,
    *,
    addon_ids: list[uuid.UUID],
    starts_at: datetime,
    ends_at: datetime,
    exclude_booking_id: uuid.UUID | None = None,
) -> dict[uuid.UUID, int]:
    """Sum reserved add-on quantities across all overlapping slot-blocking bookings."""
    if not addon_ids:
        return {}
    blocking_statuses = [s.value for s in SLOT_BLOCKING_BOOKING_STATUSES]
    stmt = (
        select(BookingAddon.addon_id, func.coalesce(func.sum(BookingAddon.qty), 0))
        .join(Booking, Booking.id == BookingAddon.booking_id)
        .where(
            BookingAddon.addon_id.in_(addon_ids),
            Booking.status.in_(blocking_statuses),
            Booking.starts_at < ends_at,
            Booking.ends_at > starts_at,
        )
        .group_by(BookingAddon.addon_id)
    )
    if exclude_booking_id is not None:
        stmt = stmt.where(Booking.id != exclude_booking_id)
    rows = (await db.execute(stmt)).all()
    return {addon_id: int(total) for addon_id, total in rows}
