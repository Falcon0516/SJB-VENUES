"""Catalog API routers: public facilities/add-ons and admin catalogue management."""

import uuid
from datetime import datetime
from typing import Any

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.publishing import ArchiveOrDeleteResult, PublishReceipt, VersionHistoryItem
from app.core.redis import get_redis
from app.modules.catalog import service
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
    PublishConfirmRequest,
    ReorderRequest,
    VenueAddonRead,
    VenueAddonsReplaceRequest,
    VenueFacilitiesReplaceRequest,
    VenueFacilityRead,
)
from app.modules.rbac.deps import StaffContext, require_permission

public_router = APIRouter(tags=["Catalog"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Catalog"])


@public_router.get("/facilities", response_model=list[FacilityRead])
async def list_public_facilities(db: AsyncSession = Depends(get_db)) -> list[FacilityRead]:
    return await service.list_facilities(db)


@public_router.get("/addons", response_model=list[AddonRead])
async def list_public_addons(db: AsyncSession = Depends(get_db)) -> list[AddonRead]:
    return await service.list_addons(db, active_only=True)


@public_router.get("/venues/{venue_id}/addons", response_model=list[VenueAddonRead])
async def list_venue_addons(
    venue_id: uuid.UUID,
    starts_at: datetime | None = Query(default=None),
    ends_at: datetime | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
) -> list[VenueAddonRead]:
    return await service.list_venue_addons_public(
        db, venue_id, starts_at=starts_at, ends_at=ends_at
    )


@admin_router.get("/facilities", response_model=list[FacilityRead])
async def admin_list_facilities(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[FacilityRead]:
    return await service.list_facilities(db)


@admin_router.post("/facilities", response_model=FacilityRead, status_code=status.HTTP_201_CREATED)
async def admin_create_facility(
    payload: FacilityCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> FacilityRead:
    return await service.create_facility(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/facilities/reorder", response_model=list[FacilityRead])
async def admin_reorder_facilities(
    payload: ReorderRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[FacilityRead]:
    return await service.reorder_facilities(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/facilities/{facility_id}", response_model=FacilityRead)
@admin_router.patch("/facilities/{facility_id}", response_model=FacilityRead)
async def admin_update_facility(
    facility_id: uuid.UUID,
    payload: FacilityUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> FacilityRead:
    return await service.update_facility(
        db,
        redis,
        actor=staff.user,
        facility_id=facility_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/facilities/{facility_id}/assign")
async def admin_assign_facility(
    facility_id: uuid.UUID,
    payload: FacilityAssignRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    return await service.assign_facility_to_venues(
        db,
        redis,
        actor=staff.user,
        facility_id=facility_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/facilities/{facility_id}", response_model=ArchiveOrDeleteResult)
async def admin_delete_facility(
    facility_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ArchiveOrDeleteResult:
    return await service.delete_or_archive_facility(
        db,
        redis,
        actor=staff.user,
        facility_id=facility_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/venues/{venue_id}/facilities", response_model=list[VenueFacilityRead])
async def admin_replace_venue_facilities(
    venue_id: uuid.UUID,
    payload: VenueFacilitiesReplaceRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[VenueFacilityRead]:
    staff.assert_venue_access(venue_id)
    return await service.replace_venue_facilities(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/addons", response_model=list[AddonRead])
async def admin_list_addons(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[AddonRead]:
    return await service.list_addons(db, active_only=False)


@admin_router.post("/addons", response_model=AddonRead, status_code=status.HTTP_201_CREATED)
async def admin_create_addon(
    payload: AddonCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> AddonRead:
    return await service.create_addon(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/addons/reorder", response_model=list[AddonRead])
async def admin_reorder_addons(
    payload: ReorderRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[AddonRead]:
    return await service.reorder_addons(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/addons/{addon_id}", response_model=AddonRead)
@admin_router.patch("/addons/{addon_id}", response_model=AddonRead)
async def admin_update_addon(
    addon_id: uuid.UUID,
    payload: AddonUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> AddonRead:
    return await service.update_addon(
        db,
        redis,
        actor=staff.user,
        addon_id=addon_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/addons/{addon_id}/draft", response_model=AddonDraftResponse)
async def admin_save_addon_draft(
    addon_id: uuid.UUID,
    payload: AddonUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> AddonDraftResponse:
    return await service.save_addon_draft(
        db,
        actor=staff.user,
        addon_id=addon_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/addons/{addon_id}/preview", response_model=AddonDraftResponse)
async def admin_preview_addon(
    addon_id: uuid.UUID,
    _staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> AddonDraftResponse:
    return await service.preview_addon_draft(db, addon_id)


@admin_router.post("/addons/{addon_id}/publish", response_model=PublishReceipt)
async def admin_publish_addon(
    addon_id: uuid.UUID,
    payload: PublishConfirmRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.publish_addon_draft(
        db,
        redis,
        actor=staff.user,
        addon_id=addon_id,
        confirmation_token=payload.confirmation_token,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/addons/{addon_id}/versions", response_model=list[VersionHistoryItem])
async def admin_list_addon_versions(
    addon_id: uuid.UUID,
    _staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[VersionHistoryItem]:
    return await service.list_addon_versions(db, addon_id)


@admin_router.post("/addons/{addon_id}/versions/{version}/restore", response_model=PublishReceipt)
async def admin_restore_addon_version(
    addon_id: uuid.UUID,
    version: int,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.restore_addon_version(
        db,
        redis,
        actor=staff.user,
        addon_id=addon_id,
        version=version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/addons/{addon_id}/assign")
async def admin_assign_addon(
    addon_id: uuid.UUID,
    payload: AddonAssignRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    return await service.assign_addon_to_venues(
        db,
        redis,
        actor=staff.user,
        addon_id=addon_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/addons/{addon_id}", response_model=ArchiveOrDeleteResult)
async def admin_delete_addon(
    addon_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ArchiveOrDeleteResult:
    return await service.delete_or_archive_addon(
        db,
        redis,
        actor=staff.user,
        addon_id=addon_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/venues/{venue_id}/addons", response_model=list[VenueAddonRead])
async def admin_replace_venue_addons(
    venue_id: uuid.UUID,
    payload: VenueAddonsReplaceRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[VenueAddonRead]:
    staff.assert_venue_access(venue_id)
    return await service.replace_venue_addons(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
