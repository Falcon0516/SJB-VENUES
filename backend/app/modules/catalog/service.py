"""Catalog service: facilities, add-ons, SVG sanitization, draft/publish, and time-aware stock."""

import re
import uuid
from datetime import datetime
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, VersionedDocStatus
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.venues import Addon, Facility, Venue, VenueAddon, VenueFacility
from app.core.publishing import (
    ArchiveOrDeleteResult,
    EntityPublishingService,
    PublishReceipt,
    VersionHistoryItem,
    invalidate_caches,
    sanitize_svg,
)
from app.core.time import ensure_utc, utc_now
from app.modules.audit import service as audit_service
from app.modules.catalog import repository
from app.modules.catalog.schemas import (
    AddonAssignRequest,
    AddonCreate,
    AddonDraftResponse,
    AddonRead,
    AddonUpdate,
    FacilityAssignRequest,
    FacilityCreate,
    FacilityRead,
    FacilityUpdate,
    ReorderRequest,
    VenueAddonRead,
    VenueAddonsReplaceRequest,
    VenueFacilitiesReplaceRequest,
    VenueFacilityRead,
)

_SLUG_CLEAN_RE = re.compile(r"[^a-z0-9]+")


def slugify_name(name: str) -> str:
    slug = _SLUG_CLEAN_RE.sub("-", name.strip().lower()).strip("-")
    return slug or "item"


def _clean_icon(icon: str) -> str:
    stripped = icon.strip()
    if stripped.startswith("<") or "<svg" in stripped.lower():
        return sanitize_svg(stripped)
    if len(stripped) > 100:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Icon key must be <= 100 characters unless uploading valid SVG markup.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    return stripped


def _addon_snapshot(addon: Addon) -> dict[str, Any]:
    return {
        "slug": addon.slug,
        "name": addon.name,
        "description": addon.description,
        "icon": addon.icon,
        "photo_url": addon.photo_url,
        "unit": addon.unit,
        "price_paise": addon.price_paise,
        "min_qty": addon.min_qty,
        "max_qty": addon.max_qty,
        "stock": addon.stock,
        "default_tags": list(addon.default_tags),
        "is_active": addon.is_active,
    }


def _apply_addon_snapshot(addon: Addon, snap: dict[str, Any]) -> None:
    for field_name in (
        "slug",
        "name",
        "description",
        "icon",
        "photo_url",
        "unit",
        "price_paise",
        "min_qty",
        "max_qty",
        "stock",
        "default_tags",
        "is_active",
    ):
        if field_name in snap:
            setattr(addon, field_name, snap[field_name])


def _sort_addons_with_order(addons: list[Addon], order_ids: list[str]) -> list[Addon]:
    if not order_ids:
        return addons
    rank = {aid: idx for idx, aid in enumerate(order_ids)}
    return sorted(addons, key=lambda a: (rank.get(str(a.id), 10_000), a.name.lower()))


async def list_facilities(db: AsyncSession) -> list[FacilityRead]:
    rows = await repository.list_facilities(db)
    return [FacilityRead.model_validate(r) for r in rows]


async def create_facility(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: FacilityCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> FacilityRead:
    slug = payload.slug or slugify_name(payload.name)
    icon = _clean_icon(payload.icon)
    row = Facility(
        slug=slug,
        name=payload.name,
        icon=icon,
        description=payload.description,
        sort_order=payload.sort_order,
    )
    db.add(row)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Facility slug '{slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    out = FacilityRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "facility.create",
        "facility",
        row.id,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list", "catalog:facilities"], prefixes=["venues:list:", "venue:"])
    return out


async def update_facility(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    facility_id: uuid.UUID,
    payload: FacilityUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> FacilityRead:
    row = await repository.get_facility_by_id(db, facility_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Facility not found.", status_code=status.HTTP_404_NOT_FOUND)
    before = FacilityRead.model_validate(row).model_dump(mode="json")
    data = payload.model_dump(exclude_unset=True)
    if "icon" in data and data["icon"] is not None:
        data["icon"] = _clean_icon(str(data["icon"]))
    for k, v in data.items():
        setattr(row, k, v)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Facility slug '{row.slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc
    out = FacilityRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "facility.update",
        "facility",
        row.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list", "catalog:facilities"], prefixes=["venues:list:", "venue:"])
    return out


async def reorder_facilities(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: ReorderRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[FacilityRead]:
    rows = await repository.list_facilities(db)
    by_id = {r.id: r for r in rows}
    for idx, fid in enumerate(payload.ids):
        fac = by_id.get(fid)
        if fac is None:
            raise AppError(
                ErrorCode.NOT_FOUND, f"Facility '{fid}' not found.", status_code=status.HTTP_404_NOT_FOUND
            )
        fac.sort_order = idx
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "facility.reorder",
        "facility",
        "list",
        after={"ids": [str(i) for i in payload.ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:facilities"], prefixes=["venue:"])
    return await list_facilities(db)


async def assign_facility_to_venues(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    facility_id: uuid.UUID,
    payload: FacilityAssignRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    fac = await repository.get_facility_by_id(db, facility_id)
    if fac is None:
        raise AppError(ErrorCode.NOT_FOUND, "Facility not found.", status_code=status.HTTP_404_NOT_FOUND)
    venues = list(
        (await db.execute(select(Venue).where(Venue.id.in_(payload.venue_ids), Venue.archived_at.is_(None))))
        .scalars()
        .all()
    )
    if len(venues) != len(set(payload.venue_ids)):
        raise AppError(ErrorCode.NOT_FOUND, "One or more venues not found.", status_code=status.HTTP_404_NOT_FOUND)
    existing = set(
        (
            await db.execute(
                select(VenueFacility.venue_id).where(
                    VenueFacility.facility_id == facility_id,
                    VenueFacility.venue_id.in_(payload.venue_ids),
                )
            )
        )
        .scalars()
        .all()
    )
    for vid in set(payload.venue_ids):
        if vid not in existing:
            db.add(VenueFacility(venue_id=vid, facility_id=facility_id, notes=payload.notes))
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "facility.assign_venues",
        "facility",
        facility_id,
        after={"venue_ids": [str(v) for v in payload.venue_ids], "notes": payload.notes},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list"], prefixes=["venues:list:", "venue:"])
    return {"facility_id": str(facility_id), "assigned_venue_count": len(set(payload.venue_ids))}


async def replace_venue_facilities(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    venue_id: uuid.UUID,
    payload: VenueFacilitiesReplaceRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[VenueFacilityRead]:
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    fac_ids = [i.facility_id for i in payload.items]
    if fac_ids:
        found = list(
            (await db.execute(select(Facility.id).where(Facility.id.in_(fac_ids), Facility.archived_at.is_(None))))
            .scalars()
            .all()
        )
        if len(found) != len(set(fac_ids)):
            raise AppError(ErrorCode.NOT_FOUND, "One or more facilities not found.", status_code=status.HTTP_404_NOT_FOUND)
    await repository.replace_venue_facilities(
        db, venue_id, [(i.facility_id, i.notes) for i in payload.items]
    )
    await audit_service.log(
        db,
        actor,
        "venue.facilities_replace",
        "venue",
        venue_id,
        after={"facility_ids": [str(f) for f in fac_ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"])
    rows = await repository.list_venue_facilities(db, venue_id)
    return [
        VenueFacilityRead(
            id=f.id, slug=f.slug, name=f.name, icon=f.icon, description=f.description, notes=vf.notes, sort_order=f.sort_order
        )
        for f, vf in rows
    ]


async def delete_or_archive_facility(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    facility_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> ArchiveOrDeleteResult:
    row = await repository.get_facility_by_id(db, facility_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Facility not found.", status_code=status.HTTP_404_NOT_FOUND)
    ref_count = await repository.count_facility_references(db, facility_id)
    before = FacilityRead.model_validate(row).model_dump(mode="json")
    if ref_count > 0:
        now = utc_now()
        row.archived_at = now
        await audit_service.log(
            db,
            actor,
            "facility.archive",
            "facility",
            facility_id,
            before=before,
            after={"archived_at": now.isoformat(), "reference_count": ref_count},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(redis, exact_keys=["venues:list", "catalog:facilities"], prefixes=["venues:list:", "venue:"])
        return ArchiveOrDeleteResult(
            status="ARCHIVED",
            entity="facility",
            entity_id=str(facility_id),
            reference_count=ref_count,
            archived_at=now,
        )
    await db.delete(row)
    await audit_service.log(
        db,
        actor,
        "facility.delete",
        "facility",
        facility_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list", "catalog:facilities"], prefixes=["venues:list:", "venue:"])
    return ArchiveOrDeleteResult(
        status="DELETED", entity="facility", entity_id=str(facility_id), reference_count=0
    )


async def list_addons(db: AsyncSession, *, active_only: bool = False) -> list[AddonRead]:
    addons = await repository.list_addons(db, active_only=active_only)
    order_ids = await repository.get_addon_order(db)
    sorted_addons = _sort_addons_with_order(addons, order_ids)
    return [AddonRead.model_validate(a) for a in sorted_addons]


async def list_venue_addons_public(
    db: AsyncSession,
    venue_id: uuid.UUID,
    *,
    starts_at: datetime | None = None,
    ends_at: datetime | None = None,
) -> list[VenueAddonRead]:
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    rows = await repository.list_venue_addons(db, venue_id, active_only=True)
    order_ids = await repository.get_addon_order(db)
    rank = {aid: idx for idx, aid in enumerate(order_ids)}
    rows = sorted(rows, key=lambda pair: (rank.get(str(pair[0].id), 10_000), pair[0].name.lower()))

    reserved_map: dict[uuid.UUID, int] = {}
    if starts_at is not None and ends_at is not None:
        s_utc = ensure_utc(starts_at)
        e_utc = ensure_utc(ends_at)
        if e_utc <= s_utc:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "ends_at must be strictly after starts_at.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        reserved_map = await repository.get_reserved_addon_quantities(
            db, addon_ids=[a.id for a, _ in rows], starts_at=s_utc, ends_at=e_utc
        )

    result: list[VenueAddonRead] = []
    for addon, va in rows:
        eff_price = 0 if va.is_included else (va.price_override_paise if va.price_override_paise is not None else addon.price_paise)
        eff_max = va.max_qty_override if va.max_qty_override is not None else addon.max_qty
        avail_stock: int | None = None
        if addon.stock is not None:
            avail_stock = max(0, addon.stock - reserved_map.get(addon.id, 0)) if starts_at and ends_at else addon.stock
        result.append(
            VenueAddonRead(
                id=addon.id,
                slug=addon.slug,
                name=addon.name,
                description=addon.description,
                icon=addon.icon,
                photo_url=addon.photo_url,
                unit=addon.unit,
                price_paise=eff_price,
                base_price_paise=addon.price_paise,
                price_override_paise=va.price_override_paise,
                min_qty=addon.min_qty,
                max_qty=eff_max,
                stock=addon.stock,
                available_stock=avail_stock,
                is_included=va.is_included,
                default_tags=list(addon.default_tags),
            )
        )
    return result


async def create_addon(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: AddonCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> AddonRead:
    slug = payload.slug or slugify_name(payload.name)
    row = Addon(
        slug=slug,
        name=payload.name,
        description=payload.description,
        icon=payload.icon,
        photo_url=payload.photo_url,
        unit=payload.unit.value,
        price_paise=payload.price_paise,
        min_qty=payload.min_qty,
        max_qty=payload.max_qty,
        stock=payload.stock,
        default_tags=payload.default_tags,
        is_active=payload.is_active,
    )
    db.add(row)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Add-on slug '{slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    await EntityPublishingService.record_initial_version(
        db,
        entity_type="addon",
        entity_id=str(row.id),
        snapshot=_addon_snapshot(row),
        actor=actor,
        status_val=VersionedDocStatus.PUBLISHED,
    )
    out = AddonRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "addon.create",
        "addon",
        row.id,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
    return out


async def update_addon(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    addon_id: uuid.UUID,
    payload: AddonUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> AddonRead:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    before = AddonRead.model_validate(row).model_dump(mode="json")
    data = payload.model_dump(exclude_unset=True)
    for k, v in data.items():
        if k == "unit" and v is not None:
            setattr(row, k, v.value if hasattr(v, "value") else v)
        else:
            setattr(row, k, v)
    if row.max_qty < row.min_qty:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "max_qty must be >= min_qty.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            f"Add-on slug '{row.slug}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc
    await EntityPublishingService.sync_published_snapshot(
        db,
        entity_type="addon",
        entity_id=str(row.id),
        snapshot=_addon_snapshot(row),
        actor=actor,
    )
    out = AddonRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "addon.update",
        "addon",
        row.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["catalog:addons"], prefixes=["venue:", "venues:list:"]
    )
    return out


async def save_addon_draft(
    db: AsyncSession,
    *,
    actor: User,
    addon_id: uuid.UUID,
    payload: AddonUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> AddonDraftResponse:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    base_snap = _addon_snapshot(row)
    updates = payload.model_dump(exclude_unset=True)
    for k, v in updates.items():
        base_snap[k] = v.value if hasattr(v, "value") else v
    bundle = await EntityPublishingService.save_draft(
        db,
        entity_type="addon",
        entity_id=str(addon_id),
        snapshot=base_snap,
        actor=actor,
        fallback_published=_addon_snapshot(row),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return AddonDraftResponse(
        addon_id=addon_id,
        published_version=bundle.published_version,
        has_pending_draft=bundle.has_pending_draft,
        draft=bundle.draft_snapshot,
        diff_summary=bundle.diff_summary,
        confirmation_token=bundle.confirmation_token,
    )


async def preview_addon_draft(db: AsyncSession, addon_id: uuid.UUID) -> AddonDraftResponse:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    bundle = await EntityPublishingService.get_preview(
        db,
        entity_type="addon",
        entity_id=str(addon_id),
        fallback_snapshot=_addon_snapshot(row),
    )
    return AddonDraftResponse(
        addon_id=addon_id,
        published_version=bundle.published_version,
        has_pending_draft=bundle.has_pending_draft,
        draft=bundle.draft_snapshot,
        diff_summary=bundle.diff_summary,
        confirmation_token=bundle.confirmation_token,
    )


async def publish_addon_draft(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    addon_id: uuid.UUID,
    confirmation_token: str | None,
    change_note: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    snap, receipt = await EntityPublishingService.publish_draft(
        db,
        entity_type="addon",
        entity_id=str(addon_id),
        confirmation_token=confirmation_token,
        actor=actor,
        fallback_snapshot=_addon_snapshot(row),
        change_note=change_note,
        redis=redis,
        cache_keys=["catalog:addons"],
        cache_prefixes=["venue:"],
        ip=ip,
        request_id=request_id,
    )
    _apply_addon_snapshot(row, snap)
    await db.commit()
    return receipt


async def list_addon_versions(db: AsyncSession, addon_id: uuid.UUID) -> list[VersionHistoryItem]:
    row = await repository.get_addon_by_id(db, addon_id, include_archived=True)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    return await EntityPublishingService.list_versions(
        db, entity_type="addon", entity_id=str(addon_id)
    )


async def restore_addon_version(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    addon_id: uuid.UUID,
    version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    snap, receipt = await EntityPublishingService.restore_version(
        db,
        entity_type="addon",
        entity_id=str(addon_id),
        target_version=version,
        actor=actor,
        redis=redis,
        cache_keys=["catalog:addons"],
        cache_prefixes=["venue:"],
        ip=ip,
        request_id=request_id,
    )
    _apply_addon_snapshot(row, snap)
    await db.commit()
    return receipt


async def reorder_addons(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: ReorderRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[AddonRead]:
    existing_ids = {a.id for a in await repository.list_addons(db)}
    for aid in payload.ids:
        if aid not in existing_ids:
            raise AppError(
                ErrorCode.NOT_FOUND, f"Add-on '{aid}' not found.", status_code=status.HTTP_404_NOT_FOUND
            )
    await repository.save_addon_order(db, payload.ids, actor.id)
    await audit_service.log(
        db,
        actor,
        "addon.reorder",
        "addon",
        "list",
        after={"ids": [str(i) for i in payload.ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
    return await list_addons(db)


async def assign_addon_to_venues(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    addon_id: uuid.UUID,
    payload: AddonAssignRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    addon = await repository.get_addon_by_id(db, addon_id)
    if addon is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    vids = [a.venue_id for a in payload.assignments]
    found = list(
        (await db.execute(select(Venue.id).where(Venue.id.in_(vids), Venue.archived_at.is_(None))))
        .scalars()
        .all()
    )
    if len(found) != len(set(vids)):
        raise AppError(ErrorCode.NOT_FOUND, "One or more venues not found.", status_code=status.HTTP_404_NOT_FOUND)
    existing = {
        va.venue_id: va
        for va in (
            await db.execute(
                select(VenueAddon).where(
                    VenueAddon.addon_id == addon_id, VenueAddon.venue_id.in_(vids)
                )
            )
        )
        .scalars()
        .all()
    }
    for item in payload.assignments:
        va = existing.get(item.venue_id)
        if va is None:
            db.add(
                VenueAddon(
                    venue_id=item.venue_id,
                    addon_id=addon_id,
                    price_override_paise=item.price_override_paise,
                    max_qty_override=item.max_qty_override,
                    is_included=item.is_included,
                )
            )
        else:
            va.price_override_paise = item.price_override_paise
            va.max_qty_override = item.max_qty_override
            va.is_included = item.is_included
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "addon.assign_venues",
        "addon",
        addon_id,
        after={"venue_ids": [str(v) for v in vids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
    return {"addon_id": str(addon_id), "assigned_venue_count": len(payload.assignments)}


async def replace_venue_addons(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    venue_id: uuid.UUID,
    payload: VenueAddonsReplaceRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[VenueAddonRead]:
    venue = await repository.get_venue_by_id(db, venue_id)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    addon_ids = [i.addon_id for i in payload.items]
    if addon_ids:
        found = list(
            (await db.execute(select(Addon.id).where(Addon.id.in_(addon_ids), Addon.archived_at.is_(None))))
            .scalars()
            .all()
        )
        if len(found) != len(set(addon_ids)):
            raise AppError(ErrorCode.NOT_FOUND, "One or more add-ons not found.", status_code=status.HTTP_404_NOT_FOUND)
    await repository.replace_venue_addons(
        db,
        venue_id,
        [(i.addon_id, i.price_override_paise, i.max_qty_override, i.is_included) for i in payload.items],
    )
    await audit_service.log(
        db,
        actor,
        "venue.addons_replace",
        "venue",
        venue_id,
        after={"addon_ids": [str(a) for a in addon_ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=[f"venue:{venue.slug}"], prefixes=["venues:list:"])
    return await list_venue_addons_public(db, venue_id)


async def delete_or_archive_addon(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    addon_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> ArchiveOrDeleteResult:
    row = await repository.get_addon_by_id(db, addon_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    ref_count = await repository.count_addon_booking_references(db, addon_id)
    before = AddonRead.model_validate(row).model_dump(mode="json")
    if ref_count > 0:
        now = utc_now()
        row.archived_at = now
        row.is_active = False
        await audit_service.log(
            db,
            actor,
            "addon.archive",
            "addon",
            addon_id,
            before=before,
            after={"archived_at": now.isoformat(), "reference_count": ref_count},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
        return ArchiveOrDeleteResult(
            status="ARCHIVED",
            entity="addon",
            entity_id=str(addon_id),
            reference_count=ref_count,
            archived_at=now,
        )
    await db.delete(row)
    await audit_service.log(
        db,
        actor,
        "addon.delete",
        "addon",
        addon_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
    return ArchiveOrDeleteResult(
        status="DELETED", entity="addon", entity_id=str(addon_id), reference_count=0
    )


async def check_addon_stock(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID,
    starts_at: datetime,
    ends_at: datetime,
    requested: list[tuple[uuid.UUID, int]],
    exclude_booking_id: uuid.UUID | None = None,
) -> dict[uuid.UUID, tuple[Addon, VenueAddon | None, int]]:
    """Verify time-aware stock availability & quantity bounds for requested add-ons."""
    if not requested:
        return {}
    req_map: dict[uuid.UUID, int] = {}
    for aid, qty in requested:
        req_map[aid] = req_map.get(aid, 0) + qty

    addon_ids = list(req_map.keys())
    rows = (
        await db.execute(
            select(Addon, VenueAddon)
            .outerjoin(
                VenueAddon,
                (VenueAddon.addon_id == Addon.id) & (VenueAddon.venue_id == venue_id),
            )
            .where(Addon.id.in_(addon_ids), Addon.archived_at.is_(None), Addon.is_active.is_(True))
        )
    ).all()
    found_map = {a.id: (a, va) for a, va in rows}

    s_utc = ensure_utc(starts_at)
    e_utc = ensure_utc(ends_at)
    reserved_map = await repository.get_reserved_addon_quantities(
        db,
        addon_ids=addon_ids,
        starts_at=s_utc,
        ends_at=e_utc,
        exclude_booking_id=exclude_booking_id,
    )

    verified: dict[uuid.UUID, tuple[Addon, VenueAddon | None, int]] = {}
    for aid, qty in req_map.items():
        pair = found_map.get(aid)
        if pair is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                f"Add-on '{aid}' not found or inactive.",
                details={"addon_id": str(aid)},
                status_code=status.HTTP_404_NOT_FOUND,
            )
        addon, va = pair
        eff_max = va.max_qty_override if va and va.max_qty_override is not None else addon.max_qty
        if qty < addon.min_qty or qty > eff_max:
            raise AppError(
                ErrorCode.ADDON_STOCK,
                f"Requested quantity {qty} for '{addon.name}' must be between {addon.min_qty} and {eff_max}.",
                details={
                    "addon_id": str(aid),
                    "requested_qty": qty,
                    "min_qty": addon.min_qty,
                    "max_qty": eff_max,
                },
                status_code=status.HTTP_409_CONFLICT,
            )
        if addon.stock is not None:
            reserved = reserved_map.get(aid, 0)
            available = max(0, addon.stock - reserved)
            if qty > available:
                raise AppError(
                    ErrorCode.ADDON_STOCK,
                    f"Insufficient stock for '{addon.name}' during requested slot (available: {available}, requested: {qty}).",
                    details={
                        "addon_id": str(aid),
                        "total_stock": addon.stock,
                        "reserved_qty": reserved,
                        "available_qty": available,
                        "requested_qty": qty,
                    },
                    status_code=status.HTTP_409_CONFLICT,
                )
        eff_price = 0 if (va and va.is_included) else (
            va.price_override_paise if (va and va.price_override_paise is not None) else addon.price_paise
        )
        verified[aid] = (addon, va, eff_price)
    return verified
