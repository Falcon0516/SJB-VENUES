"""Media service: presigned PUT generation, upload validation, variant orchestration, and CRUD."""

import re
import uuid
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import ErrorCode, MediaKind
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.venues import Addon, Venue, VenueMedia
from app.core.publishing import invalidate_caches
from app.modules.audit import service as audit_service
from app.modules.media.processor import (
    ALLOWED_IMAGE_MIMES,
    ALLOWED_VIDEO_MIMES,
    MAX_IMAGE_BYTES,
    MIN_PHOTO_LONG_SIDE,
    process_image_to_storage,
    validate_image_bytes,
)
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
from app.modules.media.tasks import enqueue_media_job, process_venue_media_record

_FILENAME_CLEAN_RE = re.compile(r"[^a-zA-Z0-9._-]+")


def _safe_filename(name: str) -> str:
    cleaned = _FILENAME_CLEAN_RE.sub("_", name.strip()).strip("._")
    return cleaned[:100] or "upload.bin"


def venue_media_to_read(media: VenueMedia) -> VenueMediaRead:
    uv = dict(media.url_variants) if isinstance(media.url_variants, dict) else {}
    return VenueMediaRead(
        id=media.id,
        venue_id=media.venue_id,
        storage_key=media.storage_key,
        kind=media.kind,
        caption=media.caption,
        alt_text=uv.get("alt_text"),
        sort_order=media.sort_order,
        is_cover=media.is_cover,
        status=str(uv.get("status", "ready")),
        blurhash=media.blurhash,
        dominant_color=uv.get("dominant_color"),
        url_variants=uv,
        mime=media.mime,
        size_bytes=media.size_bytes,
        width=media.width,
        height=media.height,
        created_at=media.created_at,
        updated_at=media.updated_at,
    )


async def presign_upload(
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    payload: MediaPresignRequest,
) -> MediaPresignResponse:
    mime = payload.mime.lower().strip()
    allowed_mimes = (
        ALLOWED_IMAGE_MIMES | ALLOWED_VIDEO_MIMES
        if payload.purpose in {"venue_video", "venue_360"}
        else ALLOWED_IMAGE_MIMES
    )
    if mime not in allowed_mimes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"Unsupported MIME type '{mime}' for purpose '{payload.purpose}'.",
            details={"mime": mime, "allowed": sorted(allowed_mimes)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    max_bytes = MAX_IMAGE_BYTES if payload.purpose not in {"venue_video"} else 100 * 1024 * 1024
    if payload.size_bytes > max_bytes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"File size exceeds limit ({max_bytes // (1024 * 1024)} MB).",
            details={"size_bytes": payload.size_bytes, "max_bytes": max_bytes},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    safe_name = _safe_filename(payload.filename)
    key = f"uploads/{payload.purpose}/{new_uuid7()}/{safe_name}"
    presigned = await adapters.storage.presign_put(
        bucket=settings.s3_bucket,
        key=key,
        content_type=mime,
        expires_in=900,
    )
    return MediaPresignResponse(
        upload_url=presigned.upload_url,
        storage_key=presigned.storage_key,
        bucket=presigned.bucket,
        public_url=presigned.public_url,
        headers=presigned.headers,
        expires_in=presigned.expires_in,
    )


async def complete_venue_media(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    settings: Settings,
    *,
    actor: User,
    venue_id: uuid.UUID,
    payload: VenueMediaCompleteRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> VenueMediaRead:
    venue = (
        await db.execute(select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None)))
    ).scalar_one_or_none()
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)

    next_order = payload.sort_order
    if next_order is None:
        max_order = (
            await db.execute(
                select(func.coalesce(func.max(VenueMedia.sort_order), -1)).where(
                    VenueMedia.venue_id == venue_id, VenueMedia.archived_at.is_(None)
                )
            )
        ).scalar_one()
        next_order = int(max_order) + 1

    if payload.is_cover:
        await db.execute(
            update(VenueMedia)
            .where(VenueMedia.venue_id == venue_id)
            .values(is_cover=False)
        )

    if payload.kind in {MediaKind.PHOTO, MediaKind.FLOORPLAN} and payload.storage_key:
        try:
            head = await adapters.storage.head_object(
                bucket=settings.s3_bucket, key=payload.storage_key
            )
            raw_bytes = await adapters.storage.get_bytes(
                bucket=settings.s3_bucket, key=payload.storage_key
            )
        except Exception as exc:
            raise AppError(
                ErrorCode.UPLOAD_INVALID,
                "Uploaded object could not be retrieved from storage.",
                details={"storage_key": payload.storage_key},
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            ) from exc

        content_len = int(head.get("ContentLength", len(raw_bytes)))
        if content_len > MAX_IMAGE_BYTES:
            raise AppError(
                ErrorCode.UPLOAD_INVALID,
                "Uploaded file exceeds 15 MB limit.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )

        min_long = MIN_PHOTO_LONG_SIDE if payload.kind == MediaKind.PHOTO else 320
        info = validate_image_bytes(raw_bytes, min_long_side=min_long)
        url_variants: dict[str, Any] = {
            "status": "processing",
            "original": adapters.storage.build_public_url(payload.storage_key),
        }
        if payload.alt_text is not None:
            url_variants["alt_text"] = payload.alt_text

        media = VenueMedia(
            venue_id=venue_id,
            storage_key=payload.storage_key,
            url_variants=url_variants,
            caption=payload.caption,
            sort_order=next_order,
            is_cover=payload.is_cover,
            kind=payload.kind.value,
            mime=info.mime,
            size_bytes=info.size_bytes,
            width=info.width,
            height=info.height,
        )
        db.add(media)
        await db.flush()

        if payload.process_sync:
            await process_venue_media_record(
                db, media=media, adapters=adapters, settings=settings
            )

        out = venue_media_to_read(media)
        await audit_service.log(
            db,
            actor,
            "venue_media.create",
            "venue_media",
            media.id,
            after=out.model_dump(mode="json"),
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(
            redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
        )
        if not payload.process_sync:
            await enqueue_media_job(settings, media.id)
        return venue_media_to_read(media)

    # Video / 360 tour / external floorplan URL
    url = (
        adapters.storage.build_public_url(payload.storage_key)
        if payload.storage_key
        else payload.external_url
    )
    variants: dict[str, Any] = {"status": "ready", "url": url}
    if payload.alt_text is not None:
        variants["alt_text"] = payload.alt_text
    media = VenueMedia(
        venue_id=venue_id,
        storage_key=payload.storage_key,
        url_variants=variants,
        caption=payload.caption,
        sort_order=next_order,
        is_cover=False,
        kind=payload.kind.value,
    )
    db.add(media)
    await db.flush()
    out = venue_media_to_read(media)
    await audit_service.log(
        db,
        actor,
        "venue_media.create",
        "venue_media",
        media.id,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    return out


async def complete_generic_media(
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    payload: GenericMediaCompleteRequest,
) -> GenericMediaCompleteResponse:
    try:
        raw_bytes = await adapters.storage.get_bytes(
            bucket=settings.s3_bucket, key=payload.storage_key
        )
    except Exception as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded object not found in storage.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    min_side = (
        128
        if payload.purpose in {"logo", "signature", "profile_photo", "addon_photo"}
        else 640
    )
    processed = await process_image_to_storage(
        raw_bytes,
        prefix_key=f"media/{payload.purpose}/{new_uuid7()}",
        storage=adapters.storage,
        bucket=settings.s3_bucket,
        min_long_side=min_side,
        alt_text=payload.alt_text,
    )
    return GenericMediaCompleteResponse(
        storage_key=payload.storage_key,
        purpose=payload.purpose,
        width=processed.width,
        height=processed.height,
        size_bytes=processed.size_bytes,
        mime=processed.mime,
        blurhash=processed.blurhash_str,
        dominant_color=processed.dominant_color,
        url_variants=processed.url_variants,
    )


async def attach_addon_photo(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    settings: Settings,
    *,
    actor: User,
    addon_id: uuid.UUID,
    storage_key: str,
    alt_text: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> GenericMediaCompleteResponse:
    addon = (
        await db.execute(select(Addon).where(Addon.id == addon_id, Addon.archived_at.is_(None)))
    ).scalar_one_or_none()
    if addon is None:
        raise AppError(ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND)
    raw_bytes = await adapters.storage.get_bytes(bucket=settings.s3_bucket, key=storage_key)
    processed = await process_image_to_storage(
        raw_bytes,
        prefix_key=f"media/addons/{addon.id}",
        storage=adapters.storage,
        bucket=settings.s3_bucket,
        min_long_side=320,
        alt_text=alt_text,
    )
    before_url = addon.photo_url
    addon.photo_url = str(processed.url_variants["card"])
    await audit_service.log(
        db,
        actor,
        "addon.photo_update",
        "addon",
        addon.id,
        before={"photo_url": before_url},
        after={"photo_url": addon.photo_url},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["catalog:addons"], prefixes=["venue:"])
    return GenericMediaCompleteResponse(
        storage_key=storage_key,
        purpose="addon_photo",
        width=processed.width,
        height=processed.height,
        size_bytes=processed.size_bytes,
        mime=processed.mime,
        blurhash=processed.blurhash_str,
        dominant_color=processed.dominant_color,
        url_variants=processed.url_variants,
    )


async def reorder_venue_media(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    venue_id: uuid.UUID,
    payload: VenueMediaReorderRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[VenueMediaRead]:
    venue = (
        await db.execute(select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None)))
    ).scalar_one_or_none()
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    rows = list(
        (
            await db.execute(
                select(VenueMedia).where(
                    VenueMedia.venue_id == venue_id, VenueMedia.archived_at.is_(None)
                )
            )
        )
        .scalars()
        .all()
    )
    by_id = {m.id: m for m in rows}
    if set(payload.media_ids) != set(by_id.keys()) or len(payload.media_ids) != len(by_id):
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "media_ids must include every active media item for the venue exactly once.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    for idx, mid in enumerate(payload.media_ids):
        by_id[mid].sort_order = idx
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "venue_media.reorder",
        "venue",
        venue_id,
        after={"media_ids": [str(m) for m in payload.media_ids]},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    ordered = sorted(rows, key=lambda m: m.sort_order)
    return [venue_media_to_read(m) for m in ordered]


async def update_venue_media(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    venue_id: uuid.UUID,
    media_id: uuid.UUID,
    payload: VenueMediaUpdateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> VenueMediaRead:
    venue = (
        await db.execute(select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None)))
    ).scalar_one_or_none()
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    media = (
        await db.execute(
            select(VenueMedia).where(
                VenueMedia.id == media_id,
                VenueMedia.venue_id == venue_id,
                VenueMedia.archived_at.is_(None),
            )
        )
    ).scalar_one_or_none()
    if media is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue media not found.", status_code=status.HTTP_404_NOT_FOUND)

    before = venue_media_to_read(media).model_dump(mode="json")
    if payload.caption is not None:
        media.caption = payload.caption
    if payload.alt_text is not None:
        uv = dict(media.url_variants) if isinstance(media.url_variants, dict) else {}
        uv["alt_text"] = payload.alt_text
        media.url_variants = uv
    if payload.is_cover is True:
        await db.execute(
            update(VenueMedia)
            .where(VenueMedia.venue_id == venue_id, VenueMedia.id != media_id)
            .values(is_cover=False)
        )
        media.is_cover = True
    elif payload.is_cover is False:
        media.is_cover = False

    await db.flush()
    out = venue_media_to_read(media)
    await audit_service.log(
        db,
        actor,
        "venue_media.update",
        "venue_media",
        media.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    return out


async def delete_venue_media(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    venue_id: uuid.UUID,
    media_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    venue = (
        await db.execute(select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None)))
    ).scalar_one_or_none()
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    media = (
        await db.execute(
            select(VenueMedia).where(
                VenueMedia.id == media_id,
                VenueMedia.venue_id == venue_id,
                VenueMedia.archived_at.is_(None),
            )
        )
    ).scalar_one_or_none()
    if media is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue media not found.", status_code=status.HTTP_404_NOT_FOUND)

    before = venue_media_to_read(media).model_dump(mode="json")
    await db.execute(delete(VenueMedia).where(VenueMedia.id == media_id))
    await audit_service.log(
        db,
        actor,
        "venue_media.delete",
        "venue_media",
        media_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    return {"status": "DELETED", "media_id": str(media_id)}
