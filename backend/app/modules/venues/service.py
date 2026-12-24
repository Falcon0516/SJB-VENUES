"""Venues service: discovery, availability calculation, publishing, booking mode, reviews, favourites."""

import json
import re
import uuid
from datetime import date, datetime, time, timedelta
from typing import Any, Literal

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    BookingMode,
    BookingStatus,
    ErrorCode,
    PermissionCode,
    RenterCategory,
    ReviewStatus,
    VenueStatus,
    VersionedDocStatus,
)
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.bookings import Block, Booking
from app.core.models.content import Favourite, Review
from app.core.models.venues import RateCard, Venue, VenueAddon, VenueFacility
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.publishing import (
    ArchiveOrDeleteResult,
    EntityPublishingService,
    PublishReceipt,
    VersionHistoryItem,
    invalidate_caches,
    sanitize_html,
)
from app.core.time import IST, ensure_utc, to_ist, utc_now
from app.modules.audit import service as audit_service
from app.modules.catalog.schemas import VenueAddonRead, VenueFacilityRead
from app.modules.media.service import venue_media_to_read
from app.modules.pricing.schemas import RateCardRead
from app.modules.rbac.deps import StaffContext
from app.modules.realtime import service as realtime_service
from app.modules.venues import repository
from app.modules.venues.schemas import (
    AdminVenueRead,
    AvailabilityHint,
    MiniAvailabilityDay,
    ReviewCreate,
    ReviewModerateRequest,
    ReviewRead,
    TimeWindow,
    VenueAvailabilityResponse,
    VenueBookingModePatch,
    VenueBookingModeResponse,
    VenueCoordinatorsRequest,
    VenueCreate,
    VenueDetailRead,
    VenueDraftPreviewResponse,
    VenueReviewsPage,
    VenueSummaryRead,
    VenueUpdate,
    default_venue_hours,
)

_SLUG_CLEAN_RE = re.compile(r"[^a-z0-9]+")
_WEEKDAY_KEYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
VENUES_LIST_CACHE_PREFIX = "venues:list:"
VENUE_DETAIL_CACHE_PREFIX = "venue:"
VENUE_CACHE_TTL = 300


def _slugify(name: str) -> str:
    s = _SLUG_CLEAN_RE.sub("-", name.strip().lower()).strip("-")
    return s or "venue"


def _normalize_hours(hours_dict: dict[str, Any] | None) -> dict[str, Any]:
    if not hours_dict:
        return default_venue_hours()
    normalized: dict[str, Any] = {}
    for wd in _WEEKDAY_KEYS:
        raw_day = hours_dict.get(wd)
        if not isinstance(raw_day, dict):
            normalized[wd] = default_venue_hours()[wd]
            continue
        closed = bool(raw_day.get("closed", False))
        ranges = raw_day.get("ranges")
        if not closed and not ranges and raw_day.get("open") and raw_day.get("close"):
            ranges = [{"open": str(raw_day["open"]), "close": str(raw_day["close"])}]
        normalized[wd] = {
            "closed": closed,
            "open": str(raw_day.get("open") or (ranges[0]["open"] if ranges else "08:00")),
            "close": str(raw_day.get("close") or (ranges[-1]["close"] if ranges else "20:00")),
            "ranges": list(ranges) if isinstance(ranges, list) else [],
        }
    return normalized


def _extract_day_windows_ist(
    hours: dict[str, Any], target_date: date
) -> list[tuple[datetime, datetime]]:
    wd = _WEEKDAY_KEYS[target_date.weekday()]
    day_cfg = hours.get(wd) if isinstance(hours, dict) else None
    if not isinstance(day_cfg, dict):
        day_cfg = default_venue_hours()[wd]
    if day_cfg.get("closed"):
        return []
    raw_ranges = day_cfg.get("ranges") or []
    if not raw_ranges and day_cfg.get("open") and day_cfg.get("close"):
        raw_ranges = [{"open": day_cfg["open"], "close": day_cfg["close"]}]
    windows: list[tuple[datetime, datetime]] = []
    for rng in raw_ranges:
        o_str = str(rng.get("open", "08:00"))
        c_str = str(rng.get("close", "20:00"))
        oh, om = (int(x) for x in o_str.split(":"))
        ch, cm = (int(x) for x in c_str.split(":"))
        start_ist = datetime.combine(target_date, time(oh, om), tzinfo=IST)
        end_ist = datetime.combine(target_date, time(ch, cm), tzinfo=IST)
        if end_ist > start_ist:
            windows.append((ensure_utc(start_ist), ensure_utc(end_ist)))
    return windows


def _subtract_intervals(
    base_windows: list[tuple[datetime, datetime]],
    busy_windows: list[tuple[datetime, datetime]],
) -> list[tuple[datetime, datetime]]:
    free = list(base_windows)
    for b_start, b_end in sorted(busy_windows):
        next_free: list[tuple[datetime, datetime]] = []
        for f_start, f_end in free:
            if b_end <= f_start or b_start >= f_end:
                next_free.append((f_start, f_end))
            else:
                if b_start > f_start:
                    next_free.append((f_start, b_start))
                if b_end < f_end:
                    next_free.append((b_end, f_end))
        free = next_free
    return [w for w in free if w[1] > w[0]]


def _extract_block_bounds(blk: Block) -> tuple[datetime, datetime] | None:
    rng = blk.range
    if rng is None:
        return None
    lower = getattr(rng, "lower", None)
    upper = getattr(rng, "upper", None)
    if lower is None or upper is None:
        return None
    return ensure_utc(lower), ensure_utc(upper)


def _compute_day_availability_hint(
    venue_hours: dict[str, Any],
    buffer_minutes: int,
    target_date: date,
    bookings: list[Booking],
    blocks: list[Block],
) -> AvailabilityHint:
    op_windows = _extract_day_windows_ist(venue_hours, target_date)
    if not op_windows:
        return AvailabilityHint(date=target_date, status="closed", free_hours=0.0)

    total_op_seconds = sum((e - s).total_seconds() for s, e in op_windows)
    busy: list[tuple[datetime, datetime]] = []
    for b in bookings:
        buf = timedelta(minutes=max(buffer_minutes, b.buffer_minutes))
        busy.append((ensure_utc(b.starts_at) - buf, ensure_utc(b.ends_at) + buf))
    for blk in blocks:
        bounds = _extract_block_bounds(blk)
        if bounds:
            busy.append(bounds)

    free_windows = _subtract_intervals(op_windows, busy)
    free_seconds = sum((e - s).total_seconds() for s, e in free_windows)
    free_hours = round(free_seconds / 3600.0, 2)

    if free_seconds <= 0:
        day_status: Literal["available", "limited", "booked", "closed"] = "booked"
    elif free_seconds < total_op_seconds * 0.75:
        day_status = "limited"
    else:
        day_status = "available"
    return AvailabilityHint(date=target_date, status=day_status, free_hours=free_hours)


def _venue_meta_snapshot(
    venue: Venue,
    *,
    seating_layouts: dict[str, int] | None = None,
    video_url: str | None = None,
    tour_360_url: str | None = None,
    existing_meta: dict[str, Any] | None = None,
) -> dict[str, Any]:
    meta = existing_meta or {}
    return {
        "slug": venue.slug,
        "name": venue.name,
        "category": venue.category,
        "description": venue.description,
        "capacity": venue.capacity,
        "location_text": venue.location_text,
        "booking_mode": venue.booking_mode,
        "approval_policy_id": str(venue.approval_policy_id) if venue.approval_policy_id else None,
        "status": venue.status,
        "buffer_minutes": venue.buffer_minutes,
        "min_lead_hours": venue.min_lead_hours,
        "max_advance_days": venue.max_advance_days,
        "max_duration_hours": venue.max_duration_hours,
        "hours": dict(venue.hours),
        "tags": list(venue.tags),
        "rules_text": venue.rules_text,
        "cleaning_fee_paise": venue.cleaning_fee_paise,
        "sort_order": venue.sort_order,
        "seating_layouts": seating_layouts if seating_layouts is not None else dict(meta.get("seating_layouts", {})),
        "video_url": video_url if video_url is not None else meta.get("video_url"),
        "tour_360_url": tour_360_url if tour_360_url is not None else meta.get("tour_360_url"),
        "cancellation_override": venue.cancellation_override,
        "deposit_override": venue.deposit_override,
        "department_code": venue.department_code,
        "hod_name": venue.hod_name,
        "hod_phone": venue.hod_phone,
        "hod_email": venue.hod_email,
    }


def _apply_venue_snapshot(venue: Venue, snap: dict[str, Any]) -> None:
    simple_fields = (
        "slug",
        "name",
        "category",
        "description",
        "capacity",
        "location_text",
        "status",
        "buffer_minutes",
        "min_lead_hours",
        "max_advance_days",
        "max_duration_hours",
        "hours",
        "tags",
        "rules_text",
        "cleaning_fee_paise",
        "sort_order",
        "cancellation_override",
        "deposit_override",
        "department_code",
        "hod_name",
        "hod_phone",
        "hod_email",
    )
    for f in simple_fields:
        if f in snap:
            setattr(venue, f, snap[f])


async def _get_venue_published_meta(db: AsyncSession, venue_id: uuid.UUID) -> dict[str, Any]:
    from app.core.publishing import entity_storage_key

    pub = await EntityPublishingService.get_published_row(db, entity_storage_key("venue", venue_id))
    return dict(pub.content) if pub is not None else {}


def _check_override_permissions(
    staff: StaffContext,
    *,
    cancellation_override: dict[str, Any] | None,
    deposit_override: dict[str, Any] | None,
) -> None:
    if cancellation_override is not None and not staff.has_permission(
        PermissionCode.CONFIG_CANCELLATION
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Editing venue cancellation_override requires config.cancellation permission.",
            details={"required_permission": PermissionCode.CONFIG_CANCELLATION.value},
            status_code=status.HTTP_403_FORBIDDEN,
        )
    if deposit_override is not None and not staff.has_permission(PermissionCode.CONFIG_DEPOSIT):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Editing venue deposit_override requires config.deposit permission.",
            details={"required_permission": PermissionCode.CONFIG_DEPOSIT.value},
            status_code=status.HTTP_403_FORBIDDEN,
        )


async def list_public_venues(
    db: AsyncSession,
    redis: Redis,
    *,
    capacity: int | None = None,
    selected_date: date | None = None,
    available_only: bool = False,
    pricing_mode: Literal["hourly", "daily"] = "hourly",
    facilities: list[str] | None = None,
    min_price_paise: int | None = None,
    max_price_paise: int | None = None,
    category: str | None = None,
    q: str | None = None,
    sort: Literal[
        "featured", "price_asc", "price_desc", "capacity_asc", "capacity_desc", "rating_desc"
    ] = "featured",
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[VenueSummaryRead]:
    normalized_cat = repository.normalize_venue_category(category)
    cache_key = (
        f"{VENUES_LIST_CACHE_PREFIX}{capacity}:{selected_date}:{available_only}:{pricing_mode}:"
        f"{','.join(sorted(facilities or []))}:{min_price_paise}:{max_price_paise}:{normalized_cat}:{q}:{sort}:{cursor}:{limit}"
    )
    cached = await redis.get(cache_key)
    if cached is not None:
        return CursorPage[VenueSummaryRead].model_validate_json(cached)

    venues = await repository.list_venues(
        db,
        active_only=True,
        category=normalized_cat,
        min_capacity=capacity,
        facility_slugs=facilities,
        search_query=q,
    )
    vids = [v.id for v in venues]
    media_map = await repository.fetch_venue_media(db, vids)
    fac_map = await repository.fetch_venue_facilities(db, vids)
    rc_map = await repository.fetch_venue_rate_cards(db, vids)
    rating_map = await repository.fetch_venue_ratings(db, vids)

    bookings_by_v: dict[uuid.UUID, list[Booking]] = {}
    blocks_by_v: dict[uuid.UUID, list[Block]] = {}
    if selected_date is not None and vids:
        day_start = ensure_utc(datetime.combine(selected_date, time.min, tzinfo=IST))
        day_end = day_start + timedelta(days=1)
        bookings_by_v, blocks_by_v = await repository.fetch_venue_busy_windows(
            db, venue_ids=vids, from_utc=day_start, to_utc=day_end
        )

    summaries: list[VenueSummaryRead] = []
    for v in venues:
        venue_cards = rc_map.get(v.id, [])
        start_price = repository.compute_starting_price(
            venue_cards, pricing_mode=pricing_mode
        )
        ext_cards = [
            rc
            for rc in venue_cards
            if rc.renter_category != RenterCategory.INTERNAL.value and rc.is_active
        ]
        half_day_vals = [rc.half_day_paise for rc in ext_cards if rc.half_day_paise is not None]
        full_day_vals = [rc.full_day_paise for rc in ext_cards if rc.full_day_paise is not None]
        half_day_price = min(half_day_vals) if half_day_vals else None
        full_day_price = min(full_day_vals) if full_day_vals else None
        if min_price_paise is not None and (start_price is None or start_price < min_price_paise):
            continue
        if max_price_paise is not None and (start_price is None or start_price > max_price_paise):
            continue

        hint: AvailabilityHint | None = None
        if selected_date is not None:
            hint = _compute_day_availability_hint(
                dict(v.hours),
                v.buffer_minutes,
                selected_date,
                bookings_by_v.get(v.id, []),
                blocks_by_v.get(v.id, []),
            )
            if available_only and hint.status in {"booked", "closed"}:
                continue

        v_media = media_map.get(v.id, [])
        photo_media = [m for m in v_media if m.kind == "photo"]
        cover = next(
            (m for m in photo_media if m.is_cover),
            photo_media[0] if photo_media else None,
        )
        pub_meta = await _get_venue_published_meta(db, v.id)
        rating_avg, review_count = rating_map.get(v.id, (None, 0))
        summaries.append(
            VenueSummaryRead(
                id=v.id,
                slug=v.slug,
                name=v.name,
                category=v.category,
                capacity=v.capacity,
                location_text=v.location_text,
                booking_mode=v.booking_mode,
                status=v.status,
                tags=list(v.tags),
                starting_price_paise=start_price,
                half_day_price_paise=half_day_price,
                full_day_price_paise=full_day_price,
                pricing_mode=pricing_mode,
                rating_avg=rating_avg,
                review_count=review_count,
                cover_media=venue_media_to_read(cover) if cover else None,
                facilities=[
                    VenueFacilityRead(
                        id=f.id,
                        slug=f.slug,
                        name=f.name,
                        icon=f.icon,
                        description=f.description,
                        notes=vf.notes,
                        sort_order=f.sort_order,
                    )
                    for f, vf in fac_map.get(v.id, [])
                ],
                seating_layouts=dict(pub_meta.get("seating_layouts", {})),
                availability_hint=hint,
            )
        )

    if sort == "price_asc":
        summaries.sort(key=lambda x: (x.starting_price_paise is None, x.starting_price_paise or 0))
    elif sort == "price_desc":
        summaries.sort(key=lambda x: -(x.starting_price_paise or 0))
    elif sort == "capacity_asc":
        summaries.sort(key=lambda x: x.capacity)
    elif sort == "capacity_desc":
        summaries.sort(key=lambda x: -x.capacity)
    elif sort == "rating_desc":
        summaries.sort(key=lambda x: -(x.rating_avg or 0.0))

    offset = 0
    if cursor:
        decoded = decode_cursor(cursor)
        if decoded and "offset" in decoded:
            offset = max(0, int(decoded["offset"]))

    page_items = summaries[offset : offset + limit]
    next_cursor = (
        encode_cursor({"offset": offset + limit}) if offset + limit < len(summaries) else None
    )
    page = CursorPage[VenueSummaryRead](items=page_items, next_cursor=next_cursor)
    await redis.set(cache_key, page.model_dump_json(), ex=VENUE_CACHE_TTL)
    return page


async def _serialize_venue_detail(
    db: AsyncSession,
    venue: Venue,
    *,
    snapshot_override: dict[str, Any] | None = None,
) -> VenueDetailRead:
    pub_meta = snapshot_override if snapshot_override is not None else await _get_venue_published_meta(db, venue.id)
    media_rows = (await repository.fetch_venue_media(db, [venue.id])).get(venue.id, [])
    fac_rows = (await repository.fetch_venue_facilities(db, [venue.id])).get(venue.id, [])
    addon_rows = await repository.fetch_venue_addons(db, venue.id)
    rc_rows = (await repository.fetch_venue_rate_cards(db, [venue.id])).get(venue.id, [])
    rating_avg, review_count = (await repository.fetch_venue_ratings(db, [venue.id])).get(
        venue.id, (None, 0)
    )

    today_ist = to_ist(utc_now()).date()
    win_start = ensure_utc(datetime.combine(today_ist, time.min, tzinfo=IST))
    win_end = win_start + timedelta(days=7)
    b_map, blk_map = await repository.fetch_venue_busy_windows(
        db, venue_ids=[venue.id], from_utc=win_start, to_utc=win_end
    )
    bookings = b_map.get(venue.id, [])
    blocks = blk_map.get(venue.id, [])
    eff_hours = dict(pub_meta.get("hours", venue.hours))
    eff_buffer = int(pub_meta.get("buffer_minutes", venue.buffer_minutes))

    mini_avail: list[MiniAvailabilityDay] = []
    for offset in range(7):
        d = today_ist + timedelta(days=offset)
        day_bookings = [
            b
            for b in bookings
            if to_ist(b.starts_at).date() <= d <= to_ist(b.ends_at).date()
        ]
        hint = _compute_day_availability_hint(eff_hours, eff_buffer, d, day_bookings, blocks)
        op_strs = [
            f"{to_ist(s).strftime('%H:%M')}-{to_ist(e).strftime('%H:%M')}"
            for s, e in _extract_day_windows_ist(eff_hours, d)
        ]
        mini_avail.append(
            MiniAvailabilityDay(
                date=d,
                status=hint.status,
                open_windows=op_strs,
                booked_count=len(day_bookings),
            )
        )

    media_reads = [venue_media_to_read(m) for m in media_rows]
    photo_reads = [m for m in media_reads if m.kind == "photo"]
    cover_media = next(
        (m for m in photo_reads if m.is_cover),
        photo_reads[0] if photo_reads else None,
    )
    if cover_media is not None:
        media_reads = [cover_media, *[m for m in media_reads if m.id != cover_media.id]]
    floorplan = next((m for m in media_reads if m.kind == "floorplan"), None)
    video_media = next((m for m in media_reads if m.kind == "video"), None)
    tour_media = next((m for m in media_reads if m.kind == "360"), None)

    video_url = pub_meta.get("video_url") or (
        video_media.url_variants.get("url") if video_media else None
    )
    tour_360_url = pub_meta.get("tour_360_url") or (
        tour_media.url_variants.get("url") if tour_media else None
    )

    return VenueDetailRead(
        id=venue.id,
        slug=str(pub_meta.get("slug", venue.slug)),
        name=str(pub_meta.get("name", venue.name)),
        category=pub_meta.get("category", venue.category),
        description=str(pub_meta.get("description", venue.description)),
        capacity=int(pub_meta.get("capacity", venue.capacity)),
        seating_layouts=dict(pub_meta.get("seating_layouts", {})),
        location_text=str(pub_meta.get("location_text", venue.location_text)),
        booking_mode=venue.booking_mode,
        approval_policy_id=venue.approval_policy_id,
        status=str(pub_meta.get("status", venue.status)),
        buffer_minutes=eff_buffer,
        min_lead_hours=int(pub_meta.get("min_lead_hours", venue.min_lead_hours)),
        max_advance_days=int(pub_meta.get("max_advance_days", venue.max_advance_days)),
        max_duration_hours=pub_meta.get("max_duration_hours", venue.max_duration_hours),
        hours=eff_hours,
        tags=list(pub_meta.get("tags", venue.tags)),
        rules_text=pub_meta.get("rules_text", venue.rules_text),
        cleaning_fee_paise=int(pub_meta.get("cleaning_fee_paise", venue.cleaning_fee_paise)),
        sort_order=int(pub_meta.get("sort_order", venue.sort_order)),
        video_url=video_url,
        tour_360_url=tour_360_url,
        cover_media=cover_media,
        floorplan_media=floorplan,
        media=media_reads,
        facilities=[
            VenueFacilityRead(
                id=f.id,
                slug=f.slug,
                name=f.name,
                icon=f.icon,
                description=f.description,
                notes=vf.notes,
                sort_order=f.sort_order,
            )
            for f, vf in fac_rows
        ],
        addons=[
            VenueAddonRead(
                id=a.id,
                slug=a.slug,
                name=a.name,
                description=a.description,
                icon=a.icon,
                photo_url=a.photo_url,
                unit=a.unit,
                price_paise=0 if va.is_included else (va.price_override_paise if va.price_override_paise is not None else a.price_paise),
                base_price_paise=a.price_paise,
                price_override_paise=va.price_override_paise,
                min_qty=a.min_qty,
                max_qty=va.max_qty_override if va.max_qty_override is not None else a.max_qty,
                stock=a.stock,
                available_stock=a.stock,
                is_included=va.is_included,
                default_tags=list(a.default_tags),
            )
            for a, va in addon_rows
        ],
        rate_cards=[RateCardRead.model_validate(rc) for rc in rc_rows],
        starting_price_paise=repository.compute_starting_price(rc_rows),
        rating_avg=rating_avg,
        review_count=review_count,
        mini_availability=mini_avail,
        cancellation_override=pub_meta.get("cancellation_override", venue.cancellation_override),
        deposit_override=pub_meta.get("deposit_override", venue.deposit_override),
        created_at=venue.created_at,
        updated_at=venue.updated_at,
    )


async def get_public_venue_detail(
    db: AsyncSession, redis: Redis, slug: str
) -> VenueDetailRead:
    cache_key = f"{VENUE_DETAIL_CACHE_PREFIX}{slug}"
    cached = await redis.get(cache_key)
    if cached is not None:
        return VenueDetailRead.model_validate_json(cached)

    venue = await repository.get_venue_by_slug(db, slug, active_only=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    detail = await _serialize_venue_detail(db, venue)
    await redis.set(cache_key, detail.model_dump_json(), ex=VENUE_CACHE_TTL)
    return detail


async def get_venue_availability(
    db: AsyncSession,
    venue_id: uuid.UUID,
    *,
    from_dt: datetime,
    to_dt: datetime,
) -> VenueAvailabilityResponse:
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None or venue.status == VenueStatus.HIDDEN.value:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)

    f_utc = ensure_utc(from_dt)
    t_utc = ensure_utc(to_dt)
    if t_utc <= f_utc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "'to' must be strictly after 'from'.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if (t_utc - f_utc).days > 62:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Availability query window cannot exceed 62 days.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    b_map, blk_map = await repository.fetch_venue_busy_windows(
        db, venue_ids=[venue_id], from_utc=f_utc, to_utc=t_utc
    )
    bookings = b_map.get(venue_id, [])
    blocks = blk_map.get(venue_id, [])

    op_intervals: list[tuple[datetime, datetime]] = []
    start_ist_d = to_ist(f_utc).date()
    end_ist_d = to_ist(t_utc).date()
    cur_d = start_ist_d
    while cur_d <= end_ist_d:
        for ws, we in _extract_day_windows_ist(dict(venue.hours), cur_d):
            cs = max(f_utc, ws)
            ce = min(t_utc, we)
            if ce > cs:
                op_intervals.append((cs, ce))
        cur_d += timedelta(days=1)

    busy_windows: list[TimeWindow] = []
    busy_intervals: list[tuple[datetime, datetime]] = []
    for b in bookings:
        buf = timedelta(minutes=max(venue.buffer_minutes, b.buffer_minutes))
        bs, be = ensure_utc(b.starts_at) - buf, ensure_utc(b.ends_at) + buf
        busy_intervals.append((bs, be))
        busy_windows.append(
            TimeWindow(starts_at=bs, ends_at=be, kind="booked", label="Booked (incl. buffer)")
        )
    for blk in blocks:
        bounds = _extract_block_bounds(blk)
        if bounds:
            busy_intervals.append(bounds)
            busy_windows.append(
                TimeWindow(starts_at=bounds[0], ends_at=bounds[1], kind="blocked", label=blk.reason)
            )

    free_intervals = _subtract_intervals(op_intervals, busy_intervals)
    return VenueAvailabilityResponse(
        venue_id=venue_id,
        from_at=f_utc,
        to_at=t_utc,
        buffer_minutes=venue.buffer_minutes,
        operating_windows=[
            TimeWindow(starts_at=s, ends_at=e, kind="operating") for s, e in op_intervals
        ],
        busy_windows=busy_windows,
        free_windows=[
            TimeWindow(starts_at=s, ends_at=e, kind="free") for s, e in free_intervals
        ],
    )


async def list_admin_venues(db: AsyncSession, staff: StaffContext) -> list[AdminVenueRead]:
    venues = await repository.list_venues(
        db, active_only=False, assigned_venue_ids=staff.assigned_venue_ids
    )
    res: list[AdminVenueRead] = []
    for v in venues:
        res.append(await get_admin_venue(db, v.id, staff))
    return res


async def get_admin_venue(
    db: AsyncSession, venue_id: uuid.UUID, staff: StaffContext
) -> AdminVenueRead:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    detail = await _serialize_venue_detail(db, venue)
    coords = await repository.get_venue_coordinators(db, venue.id)
    from app.core.publishing import entity_storage_key

    skey = entity_storage_key("venue", venue.id)
    draft_row = await EntityPublishingService.get_draft_row(db, skey)
    pub_row = await EntityPublishingService.get_published_row(db, skey)
    has_draft = draft_row is not None and draft_row.status == VersionedDocStatus.DRAFT.value
    return AdminVenueRead(
        **detail.model_dump(),
        assigned_coordinator_ids=coords,
        department_code=venue.department_code,
        hod_name=venue.hod_name,
        hod_phone=venue.hod_phone,
        hod_email=venue.hod_email,
        published_version=pub_row.version if pub_row else 1,
        has_pending_draft=has_draft,
        pending_draft_content=dict(draft_row.content) if has_draft and draft_row is not None else None,
        archived_at=venue.archived_at,
    )


_DEFAULT_HOURLY_PAISE = 200_000


async def _resolve_unique_slug(db: AsyncSession, desired_name: str, explicit_slug: str | None) -> str:
    if explicit_slug is not None:
        return explicit_slug
    base = _slugify(desired_name)
    existing = await repository.find_matching_venue_slugs(db, base)
    if base not in existing:
        return base
    suffix = 2
    while f"{base}-{suffix}" in existing:
        suffix += 1
    return f"{base}-{suffix}"


def _derive_initial_rate_tiers(payload: VenueCreate) -> tuple[int, int, int]:
    """Resolve (hourly, half_day, full_day) in paise from explicit inputs or sensible campus defaults."""
    if payload.hourly_paise is not None:
        hourly = payload.hourly_paise
    elif payload.half_day_paise is not None:
        hourly = 0 if payload.half_day_paise == 0 else max(100, payload.half_day_paise // payload.half_day_hours)
    elif payload.full_day_paise is not None:
        hourly = 0 if payload.full_day_paise == 0 else max(100, payload.full_day_paise // payload.full_day_hours)
    else:
        hourly = _DEFAULT_HOURLY_PAISE

    half_day = payload.half_day_paise if payload.half_day_paise is not None else hourly * 4
    full_day = payload.full_day_paise if payload.full_day_paise is not None else hourly * 7
    return hourly, half_day, full_day


def _scale_individual_paise(org_paise: int) -> int:
    # Keep External Individual rates strictly synced with External Organisation rates.
    return max(0, org_paise)


async def _attach_initial_catalogue_and_rates(
    db: AsyncSession,
    venue: Venue,
    payload: VenueCreate,
) -> None:
    fac_ids = list(dict.fromkeys(payload.facility_ids))
    if fac_ids:
        valid_fac = await repository.find_valid_facility_ids(db, fac_ids)
        if len(valid_fac) != len(fac_ids):
            raise AppError(
                ErrorCode.NOT_FOUND,
                "One or more selected facilities were not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )
        for fid in fac_ids:
            db.add(VenueFacility(venue_id=venue.id, facility_id=fid))

    addon_ids = list(dict.fromkeys(payload.addon_ids))
    if addon_ids:
        valid_addons = await repository.find_valid_addon_ids(db, addon_ids)
        if len(valid_addons) != len(addon_ids):
            raise AppError(
                ErrorCode.NOT_FOUND,
                "One or more selected add-ons were not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )
        for aid in addon_ids:
            db.add(VenueAddon(venue_id=venue.id, addon_id=aid))

    has_explicit_rates = (
        payload.hourly_paise is not None
        or payload.half_day_paise is not None
        or payload.full_day_paise is not None
    )
    if payload.publish_immediately or has_explicit_rates:
        org_hourly, org_half, org_full = _derive_initial_rate_tiers(payload)
        db.add_all(
            [
                RateCard(
                    venue_id=venue.id,
                    renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                    hourly_paise=org_hourly,
                    half_day_paise=org_half,
                    full_day_paise=org_full,
                    half_day_hours=payload.half_day_hours,
                    full_day_hours=payload.full_day_hours,
                    is_active=True,
                ),
                RateCard(
                    venue_id=venue.id,
                    renter_category=RenterCategory.EXTERNAL_INDIVIDUAL.value,
                    hourly_paise=_scale_individual_paise(org_hourly),
                    half_day_paise=_scale_individual_paise(org_half),
                    full_day_paise=_scale_individual_paise(org_full),
                    half_day_hours=payload.half_day_hours,
                    full_day_hours=payload.full_day_hours,
                    is_active=True,
                ),
                RateCard(
                    venue_id=venue.id,
                    renter_category=RenterCategory.INTERNAL.value,
                    hourly_paise=0,
                    half_day_paise=0,
                    full_day_paise=0,
                    half_day_hours=payload.half_day_hours,
                    full_day_hours=payload.full_day_hours,
                    is_active=True,
                ),
            ]
        )


async def create_venue(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    payload: VenueCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> AdminVenueRead:
    _check_override_permissions(
        staff,
        cancellation_override=payload.cancellation_override,
        deposit_override=payload.deposit_override,
    )
    resolved_policy_id = payload.approval_policy_id
    if payload.booking_mode == BookingMode.REQUEST:
        if resolved_policy_id is not None:
            pol = await repository.get_approval_policy(db, resolved_policy_id)
            if pol is None:
                raise AppError(
                    ErrorCode.NOT_FOUND, "Approval policy not found.", status_code=status.HTTP_404_NOT_FOUND
                )
        else:
            default_pol = await repository.get_default_approval_policy(db)
            resolved_policy_id = default_pol.id if default_pol is not None else None

    slug = await _resolve_unique_slug(db, payload.name, payload.slug)
    sort_order = (
        payload.sort_order
        if payload.sort_order is not None
        else await repository.get_next_venue_sort_order(db)
    )
    hours_dict = _normalize_hours(
        {k: v.model_dump() for k, v in payload.hours.items()} if payload.hours else None
    )
    clean_desc = sanitize_html(payload.description)
    clean_rules = sanitize_html(payload.rules_text) if payload.rules_text else None
    db_status = payload.status.value if payload.publish_immediately else VenueStatus.HIDDEN.value

    venue = Venue(
        slug=slug,
        name=payload.name,
        category=payload.category,
        description=clean_desc,
        capacity=payload.capacity,
        location_text=payload.location_text,
        booking_mode=payload.booking_mode.value,
        approval_policy_id=resolved_policy_id,
        status=db_status,
        buffer_minutes=payload.buffer_minutes,
        min_lead_hours=payload.min_lead_hours,
        max_advance_days=payload.max_advance_days,
        max_duration_hours=payload.max_duration_hours,
        hours=hours_dict,
        tags=payload.tags,
        rules_text=clean_rules,
        cancellation_override=payload.cancellation_override,
        deposit_override=payload.deposit_override,
        cleaning_fee_paise=payload.cleaning_fee_paise,
        sort_order=sort_order,
        department_code=payload.department_code,
        hod_name=payload.hod_name,
        hod_phone=payload.hod_phone,
        hod_email=payload.hod_email,
    )
    db.add(venue)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Venue slug '{slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    await _attach_initial_catalogue_and_rates(db, venue, payload)
    await db.flush()

    snap = _venue_meta_snapshot(
        venue,
        seating_layouts=payload.seating_layouts,
        video_url=payload.video_url,
        tour_360_url=payload.tour_360_url,
    )
    snap["status"] = payload.status.value
    await EntityPublishingService.record_initial_version(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        snapshot=snap,
        actor=staff.user,
        status_val=(
            VersionedDocStatus.PUBLISHED if payload.publish_immediately else VersionedDocStatus.DRAFT
        ),
    )
    await audit_service.log(
        db,
        staff.user,
        "venue.create",
        "venue",
        venue.id,
        after=snap,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=[VENUES_LIST_CACHE_PREFIX]
    )
    await realtime_service.publish_staff_event(
        redis,
        event_type="calendar.changed",
        payload={"venue_id": str(venue.id), "slug": venue.slug, "action": "venue_created"},
        actor_id=staff.user.id,
    )
    return await get_admin_venue(db, venue.id, staff)


async def update_venue(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    payload: VenueUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> AdminVenueRead:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)

    data = payload.model_dump(exclude_unset=True)
    _check_override_permissions(
        staff,
        cancellation_override=data.get("cancellation_override"),
        deposit_override=data.get("deposit_override"),
    )
    old_slug = venue.slug
    pub_meta = await _get_venue_published_meta(db, venue.id)
    before = _venue_meta_snapshot(venue, existing_meta=pub_meta)

    if "description" in data and data["description"] is not None:
        data["description"] = sanitize_html(str(data["description"]))
    if "rules_text" in data and data["rules_text"] is not None:
        data["rules_text"] = sanitize_html(str(data["rules_text"]))
    if "hours" in data and data["hours"] is not None:
        data["hours"] = _normalize_hours(
            {k: v.model_dump() if hasattr(v, "model_dump") else v for k, v in payload.hours.items()}
            if payload.hours
            else None
        )
    if "status" in data and data["status"] is not None:
        data["status"] = data["status"].value if hasattr(data["status"], "value") else data["status"]

    has_seating = "seating_layouts" in data
    seating = data.pop("seating_layouts", None)
    has_video = "video_url" in data
    video_url = data.pop("video_url", None)
    has_tour = "tour_360_url" in data
    tour_url = data.pop("tour_360_url", None)

    for k, v in data.items():
        setattr(venue, k, v)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Venue slug '{venue.slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    after = _venue_meta_snapshot(
        venue,
        seating_layouts=seating if has_seating else None,
        video_url=video_url if has_video else None,
        tour_360_url=tour_url if has_tour else None,
        existing_meta=pub_meta,
    )
    if has_seating:
        after["seating_layouts"] = dict(seating) if seating is not None else {}
    if has_video:
        after["video_url"] = video_url
    if has_tour:
        after["tour_360_url"] = tour_url

    await EntityPublishingService.sync_published_snapshot(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        snapshot=after,
        actor=staff.user,
        create_if_missing=(venue.status != VenueStatus.HIDDEN.value),
    )
    await audit_service.log(
        db,
        staff.user,
        "venue.update",
        "venue",
        venue.id,
        before=before,
        after=after,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=["venues:list", f"venue:{old_slug}", f"venue:{venue.slug}"],
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return await get_admin_venue(db, venue.id, staff)


async def save_venue_draft(
    db: AsyncSession,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    payload: VenueUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> VenueDraftPreviewResponse:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    data = payload.model_dump(exclude_unset=True)
    _check_override_permissions(
        staff,
        cancellation_override=data.get("cancellation_override"),
        deposit_override=data.get("deposit_override"),
    )

    pub_meta = await _get_venue_published_meta(db, venue.id)
    fallback_pub = _venue_meta_snapshot(venue, existing_meta=pub_meta)

    from app.core.publishing import entity_storage_key

    existing_draft = await EntityPublishingService.get_draft_row(
        db, entity_storage_key("venue", venue.id)
    )
    snap = dict(existing_draft.content) if existing_draft is not None else dict(fallback_pub)
    if "description" in data and data["description"] is not None:
        data["description"] = sanitize_html(str(data["description"]))
    if "rules_text" in data and data["rules_text"] is not None:
        data["rules_text"] = sanitize_html(str(data["rules_text"]))
    if "hours" in data and data["hours"] is not None and payload.hours is not None:
        data["hours"] = _normalize_hours({k: v.model_dump() for k, v in payload.hours.items()})
    if "status" in data and data["status"] is not None:
        data["status"] = data["status"].value if hasattr(data["status"], "value") else data["status"]

    for k, v in data.items():
        snap[k] = v

    bundle = await EntityPublishingService.save_draft(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        snapshot=snap,
        actor=staff.user,
        fallback_published=fallback_pub,
        ip=ip,
        request_id=request_id,
    )
    preview_detail = await _serialize_venue_detail(db, venue, snapshot_override=bundle.draft_snapshot)
    await db.commit()
    return VenueDraftPreviewResponse(
        venue_id=venue.id,
        published_version=bundle.published_version,
        has_pending_draft=bundle.has_pending_draft,
        preview=preview_detail,
        diff_summary=bundle.diff_summary,
        confirmation_token=bundle.confirmation_token,
    )


async def preview_venue_draft(
    db: AsyncSession, staff: StaffContext, venue_id: uuid.UUID
) -> VenueDraftPreviewResponse:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    pub_meta = await _get_venue_published_meta(db, venue.id)
    fallback = _venue_meta_snapshot(venue, existing_meta=pub_meta)
    bundle = await EntityPublishingService.get_preview(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        fallback_snapshot=fallback,
    )
    preview_detail = await _serialize_venue_detail(db, venue, snapshot_override=bundle.draft_snapshot)
    return VenueDraftPreviewResponse(
        venue_id=venue.id,
        published_version=bundle.published_version,
        has_pending_draft=bundle.has_pending_draft,
        preview=preview_detail,
        diff_summary=bundle.diff_summary,
        confirmation_token=bundle.confirmation_token,
    )


async def publish_venue_draft(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    confirmation_token: str | None,
    change_note: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    old_slug = venue.slug
    pub_meta = await _get_venue_published_meta(db, venue.id)
    fallback = _venue_meta_snapshot(venue, existing_meta=pub_meta)

    snap, receipt = await EntityPublishingService.publish_draft(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        confirmation_token=confirmation_token,
        actor=staff.user,
        fallback_snapshot=fallback,
        change_note=change_note,
        redis=redis,
        cache_keys=["venues:list", f"venue:{old_slug}", f"venue:{snap_slug}" if (snap_slug := snap_val(pub_meta)) else f"venue:{old_slug}"],
        cache_prefixes=[VENUES_LIST_CACHE_PREFIX],
        ip=ip,
        request_id=request_id,
    )
    _apply_venue_snapshot(venue, snap)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Venue slug '{venue.slug}' conflicts with another venue.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc
    await db.commit()
    snap_slug = snap_val(pub_meta)
    keys = ["venues:list", f"venue:{old_slug}", f"venue:{venue.slug}"]
    if snap_slug:
        keys.append(f"venue:{snap_slug}")
    await invalidate_caches(
        redis,
        exact_keys=keys,
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return receipt


def snap_val(meta: dict[str, Any]) -> str | None:
    s = meta.get("slug")
    return str(s) if s else None


async def list_venue_versions(
    db: AsyncSession, staff: StaffContext, venue_id: uuid.UUID
) -> list[VersionHistoryItem]:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id, include_archived=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    return await EntityPublishingService.list_versions(
        db, entity_type="venue", entity_id=str(venue_id)
    )


async def restore_venue_version(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    old_slug = venue.slug
    snap, receipt = await EntityPublishingService.restore_version(
        db,
        entity_type="venue",
        entity_id=str(venue.id),
        target_version=version,
        actor=staff.user,
        redis=redis,
        cache_keys=["venues:list", f"venue:{old_slug}"],
        cache_prefixes=[VENUES_LIST_CACHE_PREFIX],
        ip=ip,
        request_id=request_id,
    )
    _apply_venue_snapshot(venue, snap)
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=["venues:list", f"venue:{old_slug}", f"venue:{venue.slug}"],
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return receipt


async def patch_booking_mode(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    payload: VenueBookingModePatch,
    ip: str | None = None,
    request_id: str | None = None,
) -> VenueBookingModeResponse:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)

    if payload.mode == BookingMode.REQUEST:
        if payload.approval_policy_id is None:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "approval_policy_id is required when setting booking_mode to 'request'.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        policy = await repository.get_approval_policy(db, payload.approval_policy_id)
        if policy is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                "Approval policy not found or inactive.",
                status_code=status.HTTP_404_NOT_FOUND,
            )

    before = {
        "booking_mode": venue.booking_mode,
        "approval_policy_id": str(venue.approval_policy_id) if venue.approval_policy_id else None,
    }
    venue.booking_mode = payload.mode.value
    venue.approval_policy_id = (
        payload.approval_policy_id if payload.mode == BookingMode.REQUEST else None
    )
    in_flight = await repository.count_venue_bookings(db, venue.id, only_in_flight=True)
    after = {
        "booking_mode": venue.booking_mode,
        "approval_policy_id": str(venue.approval_policy_id) if venue.approval_policy_id else None,
        "in_flight_bookings_unaffected": in_flight,
    }
    await audit_service.log(
        db,
        staff.user,
        "venue.booking_mode_update",
        "venue",
        venue.id,
        before=before,
        after=after,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=["venues:list", f"venue:{venue.slug}"],
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return VenueBookingModeResponse(
        venue_id=venue.id,
        booking_mode=venue.booking_mode,
        approval_policy_id=venue.approval_policy_id,
        in_flight_bookings_unaffected=in_flight,
    )


async def update_coordinators(
    db: AsyncSession,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    payload: VenueCoordinatorsRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[uuid.UUID]:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    if payload.user_ids:
        users = list(
            (
                await db.execute(
                    select(User.id).where(
                        User.id.in_(payload.user_ids), User.archived_at.is_(None)
                    )
                )
            )
            .scalars()
            .all()
        )
        if len(users) != len(set(payload.user_ids)):
            raise AppError(
                ErrorCode.NOT_FOUND, "One or more users not found.", status_code=status.HTTP_404_NOT_FOUND
            )
    before = await repository.get_venue_coordinators(db, venue_id)
    await repository.replace_venue_coordinators(db, venue_id, payload.user_ids)
    await audit_service.log(
        db,
        staff.user,
        "venue.coordinators_update",
        "venue",
        venue_id,
        before={"user_ids": [str(u) for u in before]},
        after={"user_ids": [str(u) for u in payload.user_ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return await repository.get_venue_coordinators(db, venue_id)


async def delete_or_archive_venue(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> ArchiveOrDeleteResult:
    staff.assert_venue_access(venue_id)
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    ref_count = await repository.count_venue_bookings(db, venue_id)
    slug = venue.slug
    before = {"slug": venue.slug, "name": venue.name, "status": venue.status}
    if ref_count > 0:
        now = utc_now()
        venue.archived_at = now
        venue.status = VenueStatus.HIDDEN.value
        await audit_service.log(
            db,
            staff.user,
            "venue.archive",
            "venue",
            venue.id,
            before=before,
            after={"archived_at": now.isoformat(), "reference_count": ref_count},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(
            redis, exact_keys=["venues:list", f"venue:{slug}"], prefixes=[VENUES_LIST_CACHE_PREFIX]
        )
        return ArchiveOrDeleteResult(
            status="ARCHIVED",
            entity="venue",
            entity_id=str(venue.id),
            reference_count=ref_count,
            archived_at=now,
        )

    await db.delete(venue)
    await audit_service.log(
        db,
        staff.user,
        "venue.delete",
        "venue",
        venue_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{slug}"], prefixes=[VENUES_LIST_CACHE_PREFIX]
    )
    return ArchiveOrDeleteResult(
        status="DELETED", entity="venue", entity_id=str(venue_id), reference_count=0
    )


async def list_venue_reviews(
    db: AsyncSession,
    redis: Redis,
    *,
    slug: str,
    cursor: str | None = None,
    limit: int = 20,
) -> VenueReviewsPage:
    venue = await repository.get_venue_by_slug(db, slug, active_only=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)

    rating_cache_key = f"venue:rating:{venue.id}"
    cached_rating = await redis.get(rating_cache_key)
    if cached_rating is not None:
        r_data = json.loads(cached_rating)
        rating_avg: float | None = r_data["rating_avg"]
        review_count: int = int(r_data["review_count"])
    else:
        rating_avg, review_count = (await repository.fetch_venue_ratings(db, [venue.id])).get(
            venue.id, (None, 0)
        )
        await redis.set(
            rating_cache_key,
            json.dumps({"rating_avg": rating_avg, "review_count": review_count}),
            ex=VENUE_CACHE_TTL,
        )

    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    if cursor:
        decoded = decode_cursor(cursor)
        if decoded:
            cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
            cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_venue_reviews_page(
        db,
        venue_id=venue.id,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last_rev, _ = page_rows[-1]
        next_cursor = encode_cursor(
            {"created_at": last_rev.created_at.isoformat(), "id": str(last_rev.id)}
        )
    return VenueReviewsPage(
        items=[
            ReviewRead(
                id=rev.id,
                booking_id=rev.booking_id,
                user_id=rev.user_id,
                reviewer_name=uname,
                venue_id=rev.venue_id,
                rating=rev.rating,
                comment=rev.comment,
                status=rev.status,
                created_at=rev.created_at,
            )
            for rev, uname in page_rows
        ],
        next_cursor=next_cursor,
        rating_avg=rating_avg,
        review_count=review_count,
    )


async def create_booking_review(
    db: AsyncSession,
    redis: Redis,
    *,
    user: User,
    booking_id: uuid.UUID,
    payload: ReviewCreate,
) -> ReviewRead:
    booking = (
        await db.execute(select(Booking).where(Booking.id == booking_id))
    ).scalar_one_or_none()
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=status.HTTP_404_NOT_FOUND)
    if booking.user_id != user.id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You can only review your own completed bookings.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    if booking.status != BookingStatus.COMPLETED.value:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            "Reviews can only be submitted after the booking is completed.",
            details={"status": booking.status},
            status_code=status.HTTP_409_CONFLICT,
        )

    existing = (
        await db.execute(select(Review).where(Review.booking_id == booking_id))
    ).scalar_one_or_none()
    if existing is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            "A review has already been submitted for this booking.",
            status_code=status.HTTP_409_CONFLICT,
        )

    rev = Review(
        booking_id=booking.id,
        user_id=user.id,
        venue_id=booking.venue_id,
        rating=payload.rating,
        comment=payload.comment,
        status=ReviewStatus.PUBLISHED.value,
    )
    db.add(rev)
    await db.flush()
    venue = await repository.get_venue_by_id(db, booking.venue_id)
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=[
            f"venue:rating:{booking.venue_id}",
            *([f"venue:{venue.slug}"] if venue else []),
        ],
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return ReviewRead(
        id=rev.id,
        booking_id=rev.booking_id,
        user_id=rev.user_id,
        reviewer_name=user.name,
        venue_id=rev.venue_id,
        rating=rev.rating,
        comment=rev.comment,
        status=rev.status,
        created_at=rev.created_at,
    )


async def moderate_review(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    review_id: uuid.UUID,
    payload: ReviewModerateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> ReviewRead:
    rev = (await db.execute(select(Review).where(Review.id == review_id))).scalar_one_or_none()
    if rev is None:
        raise AppError(ErrorCode.NOT_FOUND, "Review not found.", status_code=status.HTTP_404_NOT_FOUND)
    before = {"status": rev.status}
    rev.status = payload.status.value
    await audit_service.log(
        db,
        staff.user,
        "review.moderate",
        "review",
        rev.id,
        before=before,
        after={"status": rev.status},
        ip=ip,
        request_id=request_id,
    )
    reviewer = (await db.execute(select(User.name).where(User.id == rev.user_id))).scalar_one_or_none()
    venue = await repository.get_venue_by_id(db, rev.venue_id)
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=[
            f"venue:rating:{rev.venue_id}",
            *([f"venue:{venue.slug}"] if venue else []),
        ],
        prefixes=[VENUES_LIST_CACHE_PREFIX],
    )
    return ReviewRead(
        id=rev.id,
        booking_id=rev.booking_id,
        user_id=rev.user_id,
        reviewer_name=reviewer or "Renter",
        venue_id=rev.venue_id,
        rating=rev.rating,
        comment=rev.comment,
        status=rev.status,
        created_at=rev.created_at,
    )


async def add_favourite(
    db: AsyncSession, *, user: User, venue_id: uuid.UUID
) -> dict[str, Any]:
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None or venue.status != VenueStatus.ACTIVE.value:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    existing = (
        await db.execute(
            select(Favourite).where(
                Favourite.user_id == user.id, Favourite.venue_id == venue_id
            )
        )
    ).scalar_one_or_none()
    if existing is None:
        db.add(Favourite(user_id=user.id, venue_id=venue_id))
        await db.commit()
    return {"venue_id": str(venue_id), "favourited": True}


async def remove_favourite(
    db: AsyncSession, *, user: User, venue_id: uuid.UUID
) -> dict[str, Any]:
    await db.execute(
        delete(Favourite).where(Favourite.user_id == user.id, Favourite.venue_id == venue_id)
    )
    await db.commit()
    return {"venue_id": str(venue_id), "favourited": False}


async def list_favourites(db: AsyncSession, *, user: User) -> list[VenueSummaryRead]:
    venues = await repository.list_user_favourite_venues(db, user.id)
    vids = [v.id for v in venues]
    media_map = await repository.fetch_venue_media(db, vids)
    fac_map = await repository.fetch_venue_facilities(db, vids)
    rc_map = await repository.fetch_venue_rate_cards(db, vids)
    rating_map = await repository.fetch_venue_ratings(db, vids)
    out: list[VenueSummaryRead] = []
    for v in venues:
        v_media = media_map.get(v.id, [])
        photo_media = [m for m in v_media if m.kind == "photo"]
        cover = next(
            (m for m in photo_media if m.is_cover),
            photo_media[0] if photo_media else None,
        )
        r_avg, r_cnt = rating_map.get(v.id, (None, 0))
        out.append(
            VenueSummaryRead(
                id=v.id,
                slug=v.slug,
                name=v.name,
                category=v.category,
                capacity=v.capacity,
                location_text=v.location_text,
                booking_mode=v.booking_mode,
                status=v.status,
                tags=list(v.tags),
                starting_price_paise=repository.compute_starting_price(rc_map.get(v.id, [])),
                half_day_price_paise=min(
                    (
                        rc.half_day_paise
                        for rc in rc_map.get(v.id, [])
                        if rc.renter_category != RenterCategory.INTERNAL.value
                        and rc.is_active
                        and rc.half_day_paise is not None
                    ),
                    default=None,
                ),
                full_day_price_paise=min(
                    (
                        rc.full_day_paise
                        for rc in rc_map.get(v.id, [])
                        if rc.renter_category != RenterCategory.INTERNAL.value
                        and rc.is_active
                        and rc.full_day_paise is not None
                    ),
                    default=None,
                ),
                rating_avg=r_avg,
                review_count=r_cnt,
                cover_media=venue_media_to_read(cover) if cover else None,
                facilities=[
                    VenueFacilityRead(
                        id=f.id,
                        slug=f.slug,
                        name=f.name,
                        icon=f.icon,
                        description=f.description,
                        notes=vf.notes,
                        sort_order=f.sort_order,
                    )
                    for f, vf in fac_map.get(v.id, [])
                ],
            )
        )
    return out
