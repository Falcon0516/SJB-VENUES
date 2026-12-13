"""Database repository for customiser form lookup, batched venue loading, overlaps, and history."""

import math
import uuid
from collections import defaultdict
from datetime import datetime, timedelta
from typing import Any

from sqlalchemy import DateTime, delete, func, literal, select
from sqlalchemy.dialects.postgresql import TSTZRANGE, Range
from sqlalchemy.engine import CursorResult
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    SLOT_BLOCKING_BOOKING_STATUSES,
    FormKey,
    Locale,
    VenueStatus,
    VersionedDocStatus,
)
from app.core.models.bookings import Block, Booking
from app.core.models.content import CmsBlock, CustomiserRequest, FormDefinition
from app.core.models.venues import (
    Addon,
    Facility,
    PricingRule,
    RateCard,
    Venue,
    VenueAddon,
    VenueFacility,
    VenueMedia,
)
from app.core.publishing import entity_storage_key
from app.core.time import build_pg_tstzrange, ensure_utc, to_ist
from app.modules.customiser.rules_parser import strip_html_text
from app.modules.customiser.scorer import (
    VenueCandidate,
    VenueCandidateData,
    compute_base_rates,
    within_operating_hours,
)

__all__ = [
    "VenueCandidate",
    "VenueCandidateData",
    "delete_user_customiser_history",
    "get_published_customiser_form_schema",
    "insert_customiser_request",
    "list_active_pricing_rules",
    "list_all_active_venue_names",
    "load_candidate_venues",
]


async def get_published_customiser_form_schema(db: AsyncSession) -> dict[str, Any] | None:
    stmt = (
        select(FormDefinition.schema)
        .where(
            FormDefinition.key == FormKey.CUSTOMISER.value,
            FormDefinition.status == VersionedDocStatus.PUBLISHED.value,
        )
        .order_by(FormDefinition.version.desc())
        .limit(1)
    )
    row = (await db.execute(stmt)).scalar_one_or_none()
    return dict(row) if isinstance(row, dict) else None


async def list_all_active_venue_names(db: AsyncSession) -> list[str]:
    stmt = select(Venue.name).where(
        Venue.status == VenueStatus.ACTIVE.value,
        Venue.archived_at.is_(None),
    )
    return list((await db.execute(stmt)).scalars().all())


async def load_candidate_venues(
    db: AsyncSession,
    *,
    attendees: int = 0,
    starts_at: datetime | None = None,
    ends_at: datetime | None = None,
    default_hours: dict[str, Any] | None = None,
    include_alternatives: bool = True,
) -> list[VenueCandidateData]:
    """Load active venues meeting SQL capacity filter plus batched relations and overlap checks."""
    filters = [
        Venue.status == VenueStatus.ACTIVE.value,
        Venue.archived_at.is_(None),
    ]
    if attendees > 0:
        min_cap = math.ceil(attendees * 0.90)
        filters.append(Venue.capacity >= min_cap)

    venues = list(
        (
            await db.execute(
                select(Venue).where(*filters).order_by(Venue.sort_order.asc(), Venue.name.asc())
            )
        )
        .scalars()
        .all()
    )
    if not venues:
        return []

    venue_ids = [v.id for v in venues]

    # 1. Cover media (batched)
    media_rows = (
        await db.execute(
            select(VenueMedia)
            .where(
                VenueMedia.venue_id.in_(venue_ids),
                VenueMedia.archived_at.is_(None),
            )
            .order_by(VenueMedia.is_cover.desc(), VenueMedia.sort_order.asc())
        )
    ).scalars().all()
    cover_by_venue: dict[uuid.UUID, VenueMedia] = {}
    for m in media_rows:
        if m.venue_id not in cover_by_venue:
            cover_by_venue[m.venue_id] = m

    # 2. Facilities (batched)
    fac_rows = (
        await db.execute(
            select(VenueFacility.venue_id, Facility)
            .join(Facility, Facility.id == VenueFacility.facility_id)
            .where(
                VenueFacility.venue_id.in_(venue_ids),
                Facility.archived_at.is_(None),
            )
            .order_by(Facility.sort_order.asc())
        )
    ).all()
    fac_by_venue: dict[uuid.UUID, list[Facility]] = defaultdict(list)
    for vid, fac in fac_rows:
        fac_by_venue[vid].append(fac)

    # 3. Addons (batched)
    addon_rows = (
        await db.execute(
            select(VenueAddon, Addon)
            .join(Addon, Addon.id == VenueAddon.addon_id)
            .where(
                VenueAddon.venue_id.in_(venue_ids),
                Addon.archived_at.is_(None),
                Addon.is_active.is_(True),
            )
        )
    ).all()
    addons_by_venue: dict[uuid.UUID, list[tuple[Addon, VenueAddon]]] = defaultdict(list)
    for va, addon in addon_rows:
        addons_by_venue[va.venue_id].append((addon, va))

    # 4. Rate cards (batched)
    rc_rows = (
        await db.execute(
            select(RateCard).where(
                RateCard.venue_id.in_(venue_ids),
                RateCard.archived_at.is_(None),
                RateCard.is_active.is_(True),
            )
        )
    ).scalars().all()
    rc_by_venue: dict[uuid.UUID, list[RateCard]] = defaultdict(list)
    for rc in rc_rows:
        rc_by_venue[rc.venue_id].append(rc)

    # 4b. Published seating_layouts metadata (batched)
    storage_key_to_vid = {entity_storage_key("venue", vid): vid for vid in venue_ids}
    seating_by_venue: dict[uuid.UUID, dict[str, int]] = {}
    if storage_key_to_vid:
        pub_rows = (
            await db.execute(
                select(CmsBlock.key, CmsBlock.content)
                .where(
                    CmsBlock.key.in_(list(storage_key_to_vid.keys())),
                    CmsBlock.locale == Locale.EN.value,
                    CmsBlock.status == VersionedDocStatus.PUBLISHED.value,
                    CmsBlock.version > 0,
                )
                .order_by(CmsBlock.version.desc())
            )
        ).all()
        for pub_key, pub_content in pub_rows:
            vid = storage_key_to_vid.get(pub_key)
            if vid is None or vid in seating_by_venue or not isinstance(pub_content, dict):
                continue
            raw_layouts = pub_content.get("seating_layouts")
            if isinstance(raw_layouts, dict):
                seating_by_venue[vid] = {
                    str(k): int(val)
                    for k, val in raw_layouts.items()
                    if isinstance(val, int | float)
                }

    # 5. Availability / GiST overlap query (batched across candidate venues)
    busy_intervals: dict[uuid.UUID, list[tuple[datetime, datetime]]] = defaultdict(list)
    is_free_by_venue: dict[uuid.UUID, bool] = {vid: True for vid in venue_ids}
    alt_slots: dict[uuid.UUID, tuple[datetime, datetime]] = {}

    if starts_at is not None and ends_at is not None:
        max_buffer = max((v.buffer_minutes for v in venues), default=30)
        horizon_end = ends_at + timedelta(days=7) if include_alternatives else ends_at
        query_range: Range[datetime] = build_pg_tstzrange(
            starts_at,
            horizon_end,
            buffer_minutes=max_buffer,
        )
        blocking_statuses = [s.value for s in SLOT_BLOCKING_BOOKING_STATUSES]

        booking_overlaps = (
            await db.execute(
                select(
                    Booking.venue_id,
                    func.lower(Booking.blocked_during).cast(DateTime(timezone=True)),
                    func.upper(Booking.blocked_during).cast(DateTime(timezone=True)),
                ).where(
                    Booking.venue_id.in_(venue_ids),
                    Booking.status.in_(blocking_statuses),
                    Booking.blocked_during.op("&&")(
                        literal(query_range, type_=TSTZRANGE)
                    ),
                )
            )
        ).all()
        for vid, b_start, b_end in booking_overlaps:
            if b_start and b_end:
                busy_intervals[vid].append((ensure_utc(b_start), ensure_utc(b_end)))

        block_overlaps = (
            await db.execute(
                select(
                    Block.venue_id,
                    func.lower(Block.range).cast(DateTime(timezone=True)),
                    func.upper(Block.range).cast(DateTime(timezone=True)),
                ).where(
                    Block.venue_id.in_(venue_ids),
                    Block.is_active.is_(True),
                    Block.range.op("&&")(literal(query_range, type_=TSTZRANGE)),
                )
            )
        ).all()
        for vid, bl_start, bl_end in block_overlaps:
            if bl_start and bl_end:
                busy_intervals[vid].append((ensure_utc(bl_start), ensure_utc(bl_end)))

        duration = ends_at - starts_at
        for v in venues:
            req_start_buf = ensure_utc(starts_at) - timedelta(minutes=v.buffer_minutes)
            req_end_buf = ensure_utc(ends_at) + timedelta(minutes=v.buffer_minutes)
            intervals = busy_intervals.get(v.id, [])
            overlaps = any(
                b_s < req_end_buf and b_e > req_start_buf for b_s, b_e in intervals
            )
            if overlaps:
                is_free_by_venue[v.id] = False
                if include_alternatives:
                    alt = _find_nearest_slot(
                        v,
                        starts_at=starts_at,
                        duration=duration,
                        intervals=intervals,
                        default_hours=default_hours or {},
                    )
                    if alt is not None:
                        alt_slots[v.id] = alt

    candidates: list[VenueCandidateData] = []
    for v in venues:
        facs = fac_by_venue.get(v.id, [])
        rcs = rc_by_venue.get(v.id, [])
        candidates.append(
            VenueCandidateData(
                venue=v,
                cover_media=cover_by_venue.get(v.id),
                facilities=facs,
                addons=addons_by_venue.get(v.id, []),
                rate_cards=rcs,
                is_free=is_free_by_venue.get(v.id, True),
                nearest_alt_start=alt_slots[v.id][0] if v.id in alt_slots else None,
                nearest_alt_end=alt_slots[v.id][1] if v.id in alt_slots else None,
                description=strip_html_text(v.description),
                rules_text=strip_html_text(v.rules_text) or None,
                category=v.category,
                tags=[str(t) for t in (v.tags or [])],
                seating_layouts=seating_by_venue.get(v.id, {}),
                booking_mode=v.booking_mode,
                facility_names=[f.name for f in facs],
                facility_slugs=[f.slug for f in facs],
                base_rates=compute_base_rates(rcs),
            )
        )
    return candidates


def _find_nearest_slot(
    venue: Venue,
    *,
    starts_at: datetime,
    duration: timedelta,
    intervals: list[tuple[datetime, datetime]],
    default_hours: dict[str, Any],
) -> tuple[datetime, datetime] | None:
    base_ist = to_ist(starts_at).replace(minute=0, second=0, microsecond=0)
    for day_offset in range(0, 7):
        day_base = base_ist + timedelta(days=day_offset)
        for hour in (8, 9, 10, 11, 13, 14, 15, 16):
            cand_start = ensure_utc(day_base.replace(hour=hour))
            cand_end = cand_start + duration
            if cand_start <= ensure_utc(starts_at) and day_offset == 0 and hour == base_ist.hour:
                continue
            if not within_operating_hours(venue, cand_start, cand_end, default_hours):
                continue
            buf_s = cand_start - timedelta(minutes=venue.buffer_minutes)
            buf_e = cand_end + timedelta(minutes=venue.buffer_minutes)
            if not any(b_s < buf_e and b_e > buf_s for b_s, b_e in intervals):
                return cand_start, cand_end
    return None


async def list_active_pricing_rules(db: AsyncSession) -> list[PricingRule]:
    stmt = (
        select(PricingRule)
        .where(
            PricingRule.archived_at.is_(None),
            PricingRule.is_active.is_(True),
        )
        .order_by(PricingRule.priority.asc())
    )
    return list((await db.execute(stmt)).scalars().all())


async def insert_customiser_request(
    db: AsyncSession,
    *,
    user_id: uuid.UUID | None,
    raw_text: str | None,
    parsed: dict[str, Any],
    results: list[dict[str, Any]],
    llm_tokens_used: int,
    llm_cost_paise: int,
) -> CustomiserRequest:
    row = CustomiserRequest(
        user_id=user_id,
        raw_text=raw_text,
        parsed=parsed,
        results=results,
        llm_tokens_used=llm_tokens_used,
        llm_cost_paise=llm_cost_paise,
    )
    db.add(row)
    await db.flush()
    return row


async def delete_user_customiser_history(db: AsyncSession, user_id: uuid.UUID) -> int:
    stmt = delete(CustomiserRequest).where(CustomiserRequest.user_id == user_id)
    res = await db.execute(stmt)
    cursor_res: CursorResult[Any] = res  # type: ignore[assignment]
    return int(cursor_res.rowcount or 0)
