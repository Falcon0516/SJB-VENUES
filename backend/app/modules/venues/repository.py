"""Database queries for venues, media, rate cards, availability, reviews, and favourites."""

import uuid
from datetime import datetime

from sqlalchemy import delete, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    SLOT_BLOCKING_BOOKING_STATUSES,
    RenterCategory,
    ReviewStatus,
)
from app.core.models.auth import User
from app.core.models.bookings import Block, Booking
from app.core.models.content import Favourite, Review
from app.core.models.rbac import UserVenueAssignment
from app.core.models.venues import (
    Addon,
    ApprovalPolicy,
    Facility,
    RateCard,
    Venue,
    VenueAddon,
    VenueFacility,
    VenueMedia,
)


async def get_venue_by_id(
    db: AsyncSession, venue_id: uuid.UUID, *, include_archived: bool = False
) -> Venue | None:
    stmt = select(Venue).where(Venue.id == venue_id)
    if not include_archived:
        stmt = stmt.where(Venue.archived_at.is_(None))
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_venue_by_slug(
    db: AsyncSession, slug: str, *, active_only: bool = True
) -> Venue | None:
    stmt = select(Venue).where(Venue.slug == slug, Venue.archived_at.is_(None))
    if active_only:
        stmt = stmt.where(Venue.status == "active")
    return (await db.execute(stmt)).scalar_one_or_none()


_CATEGORY_ALIASES: dict[str, str] = {
    "auditorium": "auditorium",
    "auditoriums": "auditorium",
    "seminar": "seminar_hall",
    "seminar_hall": "seminar_hall",
    "seminar_halls": "seminar_hall",
    "gallery": "gallery",
    "galleries": "gallery",
    "sports": "sports",
    "sport": "sports",
    "conference": "conference",
    "conferences": "conference",
    "boardroom": "conference",
    "outdoor": "outdoor",
}


def normalize_venue_category(raw: str | None) -> str | None:
    if raw is None:
        return None
    slug = raw.strip().lower().replace("-", "_").replace(" ", "_")
    while "__" in slug:
        slug = slug.replace("__", "_")
    if not slug or slug == "all":
        return None
    return _CATEGORY_ALIASES.get(slug, slug)


async def list_venues(
    db: AsyncSession,
    *,
    active_only: bool = True,
    assigned_venue_ids: list[uuid.UUID] | None = None,
    category: str | None = None,
    min_capacity: int | None = None,
    facility_slugs: list[str] | None = None,
    search_query: str | None = None,
) -> list[Venue]:
    stmt = select(Venue).where(Venue.archived_at.is_(None))
    if active_only:
        stmt = stmt.where(Venue.status == "active")
    if assigned_venue_ids is not None:
        stmt = stmt.where(Venue.id.in_(assigned_venue_ids))
    normalized_cat = normalize_venue_category(category)
    if normalized_cat:
        stmt = stmt.where(func.lower(Venue.category) == normalized_cat)
    if min_capacity is not None:
        stmt = stmt.where(Venue.capacity >= min_capacity)
    if facility_slugs:
        for fslug in facility_slugs:
            subq = (
                select(VenueFacility.venue_id)
                .join(Facility, Facility.id == VenueFacility.facility_id)
                .where(Facility.slug == fslug, Facility.archived_at.is_(None))
            )
            stmt = stmt.where(Venue.id.in_(subq))
    if search_query and search_query.strip():
        q = search_query.strip()
        like_pat = f"%{q}%"
        stmt = stmt.where(
            or_(
                Venue.name.ilike(like_pat),
                Venue.location_text.ilike(like_pat),
                Venue.description.ilike(like_pat),
                func.similarity(Venue.name, q) > 0.15,
            )
        )
    stmt = stmt.order_by(Venue.sort_order.asc(), Venue.name.asc())
    return list((await db.execute(stmt)).scalars().all())


async def fetch_venue_media(db: AsyncSession, venue_ids: list[uuid.UUID]) -> dict[uuid.UUID, list[VenueMedia]]:
    if not venue_ids:
        return {}
    stmt = (
        select(VenueMedia)
        .where(VenueMedia.venue_id.in_(venue_ids), VenueMedia.archived_at.is_(None))
        .order_by(VenueMedia.sort_order.asc(), VenueMedia.created_at.asc())
    )
    grouped: dict[uuid.UUID, list[VenueMedia]] = {vid: [] for vid in venue_ids}
    for row in (await db.execute(stmt)).scalars().all():
        grouped[row.venue_id].append(row)
    return grouped


async def fetch_venue_facilities(
    db: AsyncSession, venue_ids: list[uuid.UUID]
) -> dict[uuid.UUID, list[tuple[Facility, VenueFacility]]]:
    if not venue_ids:
        return {}
    stmt = (
        select(VenueFacility.venue_id, Facility, VenueFacility)
        .join(Facility, Facility.id == VenueFacility.facility_id)
        .where(VenueFacility.venue_id.in_(venue_ids), Facility.archived_at.is_(None))
        .order_by(Facility.sort_order.asc(), Facility.name.asc())
    )
    grouped: dict[uuid.UUID, list[tuple[Facility, VenueFacility]]] = {vid: [] for vid in venue_ids}
    for vid, fac, vf in (await db.execute(stmt)).all():
        grouped[vid].append((fac, vf))
    return grouped


async def fetch_venue_addons(
    db: AsyncSession, venue_id: uuid.UUID
) -> list[tuple[Addon, VenueAddon]]:
    stmt = (
        select(Addon, VenueAddon)
        .join(VenueAddon, VenueAddon.addon_id == Addon.id)
        .where(
            VenueAddon.venue_id == venue_id,
            Addon.archived_at.is_(None),
            Addon.is_active.is_(True),
        )
        .order_by(Addon.name.asc())
    )
    return [(a, va) for a, va in (await db.execute(stmt)).all()]


async def fetch_venue_rate_cards(
    db: AsyncSession, venue_ids: list[uuid.UUID]
) -> dict[uuid.UUID, list[RateCard]]:
    if not venue_ids:
        return {}
    stmt = (
        select(RateCard)
        .where(
            RateCard.venue_id.in_(venue_ids),
            RateCard.archived_at.is_(None),
            RateCard.is_active.is_(True),
        )
        .order_by(RateCard.renter_category.asc())
    )
    grouped: dict[uuid.UUID, list[RateCard]] = {vid: [] for vid in venue_ids}
    for rc in (await db.execute(stmt)).scalars().all():
        grouped[rc.venue_id].append(rc)
    return grouped


async def fetch_venue_ratings(
    db: AsyncSession, venue_ids: list[uuid.UUID]
) -> dict[uuid.UUID, tuple[float | None, int]]:
    if not venue_ids:
        return {}
    stmt = (
        select(Review.venue_id, func.avg(Review.rating), func.count(Review.id))
        .where(
            Review.venue_id.in_(venue_ids),
            Review.status == ReviewStatus.PUBLISHED.value,
        )
        .group_by(Review.venue_id)
    )
    res: dict[uuid.UUID, tuple[float | None, int]] = {vid: (None, 0) for vid in venue_ids}
    for vid, avg_val, cnt in (await db.execute(stmt)).all():
        res[vid] = (round(float(avg_val), 2) if avg_val is not None else None, int(cnt))
    return res


async def fetch_venue_busy_windows(
    db: AsyncSession,
    *,
    venue_ids: list[uuid.UUID],
    from_utc: datetime,
    to_utc: datetime,
) -> tuple[dict[uuid.UUID, list[Booking]], dict[uuid.UUID, list[Block]]]:
    if not venue_ids:
        return {}, {}
    blocking_statuses = [s.value for s in SLOT_BLOCKING_BOOKING_STATUSES]
    b_stmt = select(Booking).where(
        Booking.venue_id.in_(venue_ids),
        Booking.status.in_(blocking_statuses),
        Booking.starts_at < to_utc,
        Booking.ends_at > from_utc,
    )
    blk_stmt = select(Block).where(
        Block.venue_id.in_(venue_ids),
        Block.is_active.is_(True),
        Block.range.op("&&")(func.tstzrange(from_utc, to_utc, "[)")),
    )
    bookings_by_v: dict[uuid.UUID, list[Booking]] = {vid: [] for vid in venue_ids}
    for b in (await db.execute(b_stmt)).scalars().all():
        bookings_by_v[b.venue_id].append(b)
    blocks_by_v: dict[uuid.UUID, list[Block]] = {vid: [] for vid in venue_ids}
    for blk in (await db.execute(blk_stmt)).scalars().all():
        blocks_by_v[blk.venue_id].append(blk)
    return bookings_by_v, blocks_by_v


async def count_venue_bookings(
    db: AsyncSession, venue_id: uuid.UUID, *, only_in_flight: bool = False
) -> int:
    stmt = select(func.count(Booking.id)).where(Booking.venue_id == venue_id)
    if only_in_flight:
        stmt = stmt.where(Booking.status.in_([s.value for s in SLOT_BLOCKING_BOOKING_STATUSES]))
    return int((await db.execute(stmt)).scalar_one() or 0)


async def get_approval_policy(db: AsyncSession, policy_id: uuid.UUID) -> ApprovalPolicy | None:
    stmt = select(ApprovalPolicy).where(
        ApprovalPolicy.id == policy_id,
        ApprovalPolicy.archived_at.is_(None),
        ApprovalPolicy.is_active.is_(True),
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_default_approval_policy(db: AsyncSession) -> ApprovalPolicy | None:
    stmt = (
        select(ApprovalPolicy)
        .where(
            ApprovalPolicy.archived_at.is_(None),
            ApprovalPolicy.is_active.is_(True),
        )
        .order_by(ApprovalPolicy.is_default.desc(), ApprovalPolicy.created_at.asc())
        .limit(1)
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def find_matching_venue_slugs(db: AsyncSession, base_slug: str) -> set[str]:
    stmt = select(Venue.slug).where(
        or_(Venue.slug == base_slug, Venue.slug.like(f"{base_slug}-%"))
    )
    return set((await db.execute(stmt)).scalars().all())


async def get_next_venue_sort_order(db: AsyncSession) -> int:
    stmt = select(func.max(Venue.sort_order)).where(Venue.archived_at.is_(None))
    current_max = (await db.execute(stmt)).scalar_one_or_none()
    return int(current_max or 0) + 1


async def find_valid_facility_ids(
    db: AsyncSession, facility_ids: list[uuid.UUID]
) -> set[uuid.UUID]:
    if not facility_ids:
        return set()
    stmt = select(Facility.id).where(
        Facility.id.in_(facility_ids),
        Facility.archived_at.is_(None),
    )
    return set((await db.execute(stmt)).scalars().all())


async def find_valid_addon_ids(
    db: AsyncSession, addon_ids: list[uuid.UUID]
) -> set[uuid.UUID]:
    if not addon_ids:
        return set()
    stmt = select(Addon.id).where(
        Addon.id.in_(addon_ids),
        Addon.archived_at.is_(None),
    )
    return set((await db.execute(stmt)).scalars().all())


async def get_venue_coordinators(db: AsyncSession, venue_id: uuid.UUID) -> list[uuid.UUID]:
    stmt = select(UserVenueAssignment.user_id).where(UserVenueAssignment.venue_id == venue_id)
    return list((await db.execute(stmt)).scalars().all())


async def replace_venue_coordinators(
    db: AsyncSession, venue_id: uuid.UUID, user_ids: list[uuid.UUID]
) -> None:
    await db.execute(delete(UserVenueAssignment).where(UserVenueAssignment.venue_id == venue_id))
    for uid in sorted(set(user_ids), key=str):
        db.add(UserVenueAssignment(user_id=uid, venue_id=venue_id))
    await db.flush()


async def list_venue_reviews_page(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID,
    cursor_created_at: datetime | None,
    cursor_id: uuid.UUID | None,
    limit: int,
) -> list[tuple[Review, str]]:
    stmt = (
        select(Review, User.name)
        .join(User, User.id == Review.user_id)
        .where(Review.venue_id == venue_id, Review.status == ReviewStatus.PUBLISHED.value)
    )
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            (Review.created_at < cursor_created_at)
            | ((Review.created_at == cursor_created_at) & (Review.id < cursor_id))
        )
    stmt = stmt.order_by(Review.created_at.desc(), Review.id.desc()).limit(limit + 1)
    return [(r, uname) for r, uname in (await db.execute(stmt)).all()]


async def list_user_favourite_venues(db: AsyncSession, user_id: uuid.UUID) -> list[Venue]:
    stmt = (
        select(Venue)
        .join(Favourite, Favourite.venue_id == Venue.id)
        .where(
            Favourite.user_id == user_id,
            Venue.archived_at.is_(None),
            Venue.status == "active",
        )
        .order_by(Favourite.created_at.desc())
    )
    return list((await db.execute(stmt)).scalars().all())


def compute_starting_price(
    rate_cards: list[RateCard], *, pricing_mode: str = "hourly"
) -> int | None:
    preferred = [
        rc for rc in rate_cards if rc.renter_category != RenterCategory.INTERNAL.value and rc.is_active
    ]
    if not preferred:
        return None
    prices: list[int] = []
    for rc in preferred:
        if pricing_mode == "daily":
            if rc.full_day_paise is not None:
                prices.append(rc.full_day_paise)
            elif rc.half_day_paise is not None:
                prices.append(rc.half_day_paise)
        else:
            if rc.hourly_paise is not None:
                prices.append(rc.hourly_paise)
            elif rc.half_day_paise is not None:
                prices.append(rc.half_day_paise)
            elif rc.full_day_paise is not None:
                prices.append(rc.full_day_paise)
    return min(prices) if prices else None
