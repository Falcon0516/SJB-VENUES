"""Media pipeline API router and public media proxy."""

import mimetypes
import uuid
from pathlib import Path
from typing import Any

from botocore.exceptions import ClientError
from fastapi import APIRouter, Depends, File, Form, Request, Response, UploadFile, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import ErrorCode, MediaKind, PermissionCode
from app.core.errors import AppError
from app.core.redis import get_redis
from app.modules.media import service
from app.modules.media.schemas import (
    AdminMediaUploadResponse,
    GenericMediaCompleteRequest,
    GenericMediaCompleteResponse,
    MediaPresignRequest,
    MediaPresignResponse,
    MediaPurpose,
    VenueMediaCompleteRequest,
    VenueMediaRead,
    VenueMediaReorderRequest,
    VenueMediaUpdateRequest,
)
from app.modules.rbac.deps import StaffContext, require_any_permission, require_permission

public_router = APIRouter(tags=["Public Media"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Media"])

_MEDIA_MIME_BY_EXT: dict[str, str] = {
    ".webp": "image/webp",
    ".avif": "image/avif",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".svg": "image/svg+xml",
    ".mp4": "video/mp4",
    ".webm": "video/webm",
}


def _guess_public_media_mime(key: str) -> str:
    ext = Path(key).suffix.lower()
    if ext in _MEDIA_MIME_BY_EXT:
        return _MEDIA_MIME_BY_EXT[ext]
    guessed, _ = mimetypes.guess_type(key)
    return guessed or "application/octet-stream"


def _sanitize_public_media_key(raw_key: str) -> str:
    clean_key = raw_key.lstrip("/")
    if not clean_key or "\\" in clean_key or "\x00" in clean_key:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Media object not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    parts = clean_key.split("/")
    if any(part in {"", ".", ".."} for part in parts):
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Media object not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    return clean_key


@public_router.api_route("/public-media/{key:path}", methods=["GET", "HEAD"])
async def proxy_public_media(
    key: str,
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> Response:
    """Stream public object-storage media over the API host without requiring direct MinIO port access."""
    clean_key = _sanitize_public_media_key(key)
    try:
        data = await adapters.storage.get_bytes(bucket=settings.s3_bucket, key=clean_key)
    except KeyError as exc:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Media object not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        ) from exc
    except ClientError as exc:
        code = str(exc.response.get("Error", {}).get("Code", ""))
        if code in {"NoSuchKey", "NoSuchBucket", "404", "NotFound"}:
            raise AppError(
                ErrorCode.NOT_FOUND,
                "Media object not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            ) from exc
        raise
    return Response(
        content=data,
        media_type=_guess_public_media_mime(clean_key),
        headers={"Cache-Control": "public, max-age=86400"},
    )


@admin_router.post("/media/presign", response_model=MediaPresignResponse)
async def presign_media_upload(
    payload: MediaPresignRequest,
    _staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.VENUES_EDIT,
            PermissionCode.CATALOG_EDIT,
            PermissionCode.CONTENT_EDIT,
            PermissionCode.BRANDING_EDIT,
            PermissionCode.CONFIG_TAX_INVOICE,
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
            PermissionCode.CONFIG_TAX_INVOICE,
        )
    ),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> GenericMediaCompleteResponse:
    return await service.complete_generic_media(
        adapters=adapters, settings=settings, payload=payload
    )


@admin_router.post("/media/upload", response_model=AdminMediaUploadResponse)
async def upload_admin_media_direct(
    request: Request,
    file: UploadFile = File(...),
    purpose: MediaPurpose = Form(...),
    venue_id: uuid.UUID | None = Form(None),
    addon_id: uuid.UUID | None = Form(None),
    kind: MediaKind = Form(MediaKind.PHOTO),
    caption: str | None = Form(None),
    alt_text: str | None = Form(None),
    is_cover: bool = Form(False),
    staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.VENUES_EDIT,
            PermissionCode.CATALOG_EDIT,
            PermissionCode.CONTENT_EDIT,
            PermissionCode.BRANDING_EDIT,
            PermissionCode.CONFIG_TAX_INVOICE,
        )
    ),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> AdminMediaUploadResponse:
    """Single-hop multipart upload for admin media (venues, add-ons, logos, signatures, CMS)."""
    max_read = (
        service.MAX_VIDEO_BYTES
        if purpose == "venue_video" or kind == MediaKind.VIDEO
        else service._effective_max_image_bytes(settings)
    )
    raw_bytes = await file.read(max_read + 1)
    return await service.upload_admin_media_direct(
        db,
        redis,
        adapters,
        settings,
        staff=staff,
        raw_bytes=raw_bytes,
        filename=file.filename,
        content_type=file.content_type,
        purpose=purpose,
        venue_id=venue_id,
        addon_id=addon_id,
        kind=kind,
        caption=caption,
        alt_text=alt_text,
        is_cover=is_cover,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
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
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> dict[str, Any]:
    staff.assert_venue_access(venue_id)
    return await service.delete_venue_media(
        db,
        redis,
        actor=staff.user,
        venue_id=venue_id,
        media_id=media_id,
        adapters=adapters,
        settings=settings,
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
