"""Database queries for rate cards and pricing rules."""

import uuid

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.models.bookings import Booking
from app.core.models.venues import Addon, PricingRule, RateCard, Venue, VenueAddon


async def get_venue_by_id(db: AsyncSession, venue_id: uuid.UUID) -> Venue | None:
    stmt = select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_rate_card_for_venue(
    db: AsyncSession, venue_id: uuid.UUID, renter_category: str
) -> RateCard | None:
    stmt = select(RateCard).where(
        RateCard.venue_id == venue_id,
        RateCard.renter_category == renter_category,
        RateCard.archived_at.is_(None),
        RateCard.is_active.is_(True),
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_rate_card_by_id(db: AsyncSession, rate_card_id: uuid.UUID) -> RateCard | None:
    stmt = select(RateCard).where(RateCard.id == rate_card_id, RateCard.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_rate_cards(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID | None = None,
    renter_category: str | None = None,
    include_archived: bool = False,
) -> list[RateCard]:
    stmt = select(RateCard)
    if not include_archived:
        stmt = stmt.where(RateCard.archived_at.is_(None))
    if venue_id is not None:
        stmt = stmt.where(RateCard.venue_id == venue_id)
    if renter_category is not None:
        stmt = stmt.where(RateCard.renter_category == renter_category)
    stmt = stmt.order_by(RateCard.venue_id.asc(), RateCard.renter_category.asc())
    return list((await db.execute(stmt)).scalars().all())


async def list_active_pricing_rules(db: AsyncSession) -> list[PricingRule]:
    stmt = (
        select(PricingRule)
        .where(PricingRule.archived_at.is_(None), PricingRule.is_active.is_(True))
        .order_by(PricingRule.priority.asc(), PricingRule.created_at.asc())
    )
    return list((await db.execute(stmt)).scalars().all())


async def list_all_pricing_rules(
    db: AsyncSession, *, include_archived: bool = False
) -> list[PricingRule]:
    stmt = select(PricingRule)
    if not include_archived:
        stmt = stmt.where(PricingRule.archived_at.is_(None))
    stmt = stmt.order_by(PricingRule.priority.asc(), PricingRule.created_at.asc())
    return list((await db.execute(stmt)).scalars().all())


async def get_pricing_rule_by_id(
    db: AsyncSession, rule_id: uuid.UUID
) -> PricingRule | None:
    stmt = select(PricingRule).where(PricingRule.id == rule_id, PricingRule.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def fetch_venue_addons_for_quote(
    db: AsyncSession, venue_id: uuid.UUID, addon_ids: list[uuid.UUID]
) -> dict[uuid.UUID, tuple[Addon, VenueAddon | None]]:
    if not addon_ids:
        return {}
    stmt = (
        select(Addon, VenueAddon)
        .outerjoin(
            VenueAddon,
            (VenueAddon.addon_id == Addon.id) & (VenueAddon.venue_id == venue_id),
        )
        .where(
            Addon.id.in_(addon_ids),
            Addon.archived_at.is_(None),
            Addon.is_active.is_(True),
        )
    )
    rows = (await db.execute(stmt)).all()
    return {addon.id: (addon, va) for addon, va in rows}


async def count_venue_bookings(db: AsyncSession, venue_id: uuid.UUID) -> int:
    stmt = select(func.count(Booking.id)).where(Booking.venue_id == venue_id)
    return int((await db.execute(stmt)).scalar_one() or 0)
