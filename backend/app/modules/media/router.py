"""Media pipeline API router."""

import uuid
from typing import Any

from fastapi import APIRouter, Depends, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.redis import get_redis
from app.modules.media import service
from app.modules.media.schemas import (
    GenericMediaCompleteRequest,
    GenericMediaCompleteResponse,
    MediaPresignRequest,
    MediaPresignResponse,
    VenueMediaCompleteRequest,
    VenueMediaRead,
    VenueMediaReorderRequest,
    VenueMediaUpdateRequest,
)
from app.modules.rbac.deps import StaffContext, require_any_permission, require_permission

admin_router = APIRouter(prefix="/admin", tags=["Admin Media"])


@admin_router.post("/media/presign", response_model=MediaPresignResponse)
async def presign_media_upload(
    payload: MediaPresignRequest,
    _staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.VENUES_EDIT,
            PermissionCode.CATALOG_EDIT,
            PermissionCode.CONTENT_EDIT,
            PermissionCode.BRANDING_EDIT,
        )
    ),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> MediaPresignResponse:
    return await service.presign_upload(adapters=adapters, settings=settings, payload=payload)


@admin_router.post("/media/complete", response_model=GenericMediaCompleteResponse)
async def complete_generic_media_upload(
    payload: GenericMediaCompleteRequest,
    _staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.VENUES_EDIT,
            PermissionCode.CATALOG_EDIT,
            PermissionCode.CONTENT_EDIT,
            PermissionCode.BRANDING_EDIT,
        )
    ),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> GenericMediaCompleteResponse:
    return await service.complete_generic_media(
        adapters=adapters, settings=settings, payload=payload
    )


@admin_router.post(
    "/venues/{venue_id}/media",
    response_model=VenueMediaRead,
    status_code=status.HTTP_201_CREATED,
)
async def complete_venue_media_upload(
    venue_id: uuid.UUID,
    payload: VenueMediaCompleteRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> VenueMediaRead:
    staff.assert_venue_access(venue_id)
    return await service.complete_venue_media(
        db,
        redis,
        adapters,
        settings,
        actor=staff.user,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/venues/{venue_id}/media/reorder", response_model=list[VenueMediaRead])
async def reorder_venue_media(
    venue_id: uuid.UUID,
    payload: VenueMediaReorderRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[VenueMediaRead]:
    staff.assert_venue_access(venue_id)
    return await service.reorder_venue_media(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.patch("/venues/{venue_id}/media/{media_id}", response_model=VenueMediaRead)
async def update_venue_media(
    venue_id: uuid.UUID,
    media_id: uuid.UUID,
    payload: VenueMediaUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueMediaRead:
    staff.assert_venue_access(venue_id)
    return await service.update_venue_media(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        media_id=media_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/venues/{venue_id}/media/{media_id}/cover", response_model=VenueMediaRead)
async def set_cover_venue_media(
    venue_id: uuid.UUID,
    media_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueMediaRead:
    staff.assert_venue_access(venue_id)
    return await service.update_venue_media(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        media_id=media_id,
        payload=VenueMediaUpdateRequest(is_cover=True),
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/venues/{venue_id}/media/{media_id}")
async def delete_venue_media(
    venue_id: uuid.UUID,
    media_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    staff.assert_venue_access(venue_id)
    return await service.delete_venue_media(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        media_id=media_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/addons/{addon_id}/photo", response_model=GenericMediaCompleteResponse)
async def attach_addon_photo(
    addon_id: uuid.UUID,
    payload: GenericMediaCompleteRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CATALOG_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> GenericMediaCompleteResponse:
    return await service.attach_addon_photo(
        db,
        redis,
        adapters,
        settings,
        actor=staff.user,
        addon_id=addon_id,
        storage_key=payload.storage_key,
        alt_text=payload.alt_text,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
