"""Media service: presigned PUT generation, upload validation, variant orchestration, and CRUD."""

import contextlib
import hashlib
import mimetypes
import re
import uuid
from typing import Any

from botocore.exceptions import ClientError
from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import ErrorCode, MediaKind, PermissionCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.venues import Addon, Venue, VenueMedia
from app.core.publishing import EntityPublishingService, invalidate_caches, sanitize_svg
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
from app.modules.media.tasks import enqueue_media_job, process_venue_media_record
from app.modules.rbac.deps import StaffContext

_FILENAME_CLEAN_RE = re.compile(r"[^a-zA-Z0-9._-]+")
MAX_VIDEO_BYTES = 100 * 1024 * 1024


def _effective_max_image_bytes(settings: Settings) -> int:
    return max(settings.max_upload_bytes, MAX_IMAGE_BYTES)


def _normalize_mime(raw_mime: str | None, filename: str | None = None) -> str:
    mime = (raw_mime or "").lower().strip().split(";")[0].strip()
    if mime == "image/jpg":
        mime = "image/jpeg"
    if (not mime or mime == "application/octet-stream") and filename:
        guessed, _ = mimetypes.guess_type(filename)
        if guessed:
            mime = guessed.lower().strip()
            if mime == "image/jpg":
                mime = "image/jpeg"
    return mime


def _allowed_mimes_for_purpose(purpose: MediaPurpose) -> frozenset[str]:
    if purpose in {"venue_video", "venue_360"}:
        return ALLOWED_IMAGE_MIMES | ALLOWED_VIDEO_MIMES
    if purpose == "logo":
        return ALLOWED_IMAGE_MIMES | {"image/svg+xml"}
    return ALLOWED_IMAGE_MIMES


async def _best_effort_delete_keys(
    adapters: AdapterRegistry, bucket: str, keys: list[str | None]
) -> None:
    seen: set[str] = set()
    for raw in keys:
        if not raw:
            continue
        clean = raw.lstrip("/")
        if not clean or clean in seen:
            continue
        seen.add(clean)
        with contextlib.suppress(Exception):
            await adapters.storage.delete_object(bucket=bucket, key=clean)


def _extract_storage_key_from_url(url: str, settings: Settings) -> str | None:
    cleaned = url.strip()
    if not cleaned:
        return None
    cdn_base = settings.cdn_base_url.rstrip("/") + "/"
    if cleaned.startswith(cdn_base):
        return cleaned[len(cdn_base) :].split("?", 1)[0].lstrip("/")
    for marker in (
        f"{settings.api_prefix.rstrip('/')}/public-media/",
        "/public-media/",
        f"/{settings.s3_bucket.strip('/')}/",
    ):
        if marker in cleaned:
            return cleaned.split(marker, 1)[1].split("?", 1)[0].lstrip("/")
    return None


def _collect_variant_keys(url_variants: Any, settings: Settings) -> list[str]:
    keys: list[str] = []
    if not isinstance(url_variants, dict):
        return keys
    for val in url_variants.values():
        if isinstance(val, str):
            extracted = _extract_storage_key_from_url(val, settings)
            if extracted:
                keys.append(extracted)
        elif isinstance(val, dict):
            keys.extend(_collect_variant_keys(val, settings))
    return keys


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
    mime = _normalize_mime(payload.mime, payload.filename)
    allowed_mimes = _allowed_mimes_for_purpose(payload.purpose)
    if mime not in allowed_mimes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"Unsupported MIME type '{mime}' for purpose '{payload.purpose}'.",
            details={"mime": mime, "allowed": sorted(allowed_mimes)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    max_bytes = (
        MAX_VIDEO_BYTES
        if payload.purpose == "venue_video"
        else _effective_max_image_bytes(settings)
    )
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

        max_img_bytes = _effective_max_image_bytes(settings)
        content_len = int(head.get("ContentLength", len(raw_bytes)))
        if content_len > max_img_bytes:
            await _best_effort_delete_keys(adapters, settings.s3_bucket, [payload.storage_key])
            raise AppError(
                ErrorCode.UPLOAD_INVALID,
                f"Uploaded file exceeds {max_img_bytes // (1024 * 1024)} MB limit.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )

        min_long = MIN_PHOTO_LONG_SIDE if payload.kind == MediaKind.PHOTO else 320
        try:
            info = validate_image_bytes(
                raw_bytes, min_long_side=min_long, max_bytes=max_img_bytes
            )
        except Exception:
            await _best_effort_delete_keys(adapters, settings.s3_bucket, [payload.storage_key])
            raise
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


async def _process_svg_logo(
    raw_bytes: bytes,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    alt_text: str | None = None,
) -> tuple[str, dict[str, Any], int]:
    try:
        raw_text = raw_bytes.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "SVG file must be UTF-8 encoded.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc
    clean_svg = sanitize_svg(raw_text)
    clean_bytes = clean_svg.encode("utf-8")
    digest = hashlib.sha256(clean_bytes).hexdigest()[:16]
    svg_key = f"media/logo/{new_uuid7()}/logo_{digest}.svg"
    public_url = await adapters.storage.put_bytes(
        bucket=settings.s3_bucket,
        key=svg_key,
        data=clean_bytes,
        content_type="image/svg+xml",
    )
    variants: dict[str, Any] = {
        "status": "ready",
        "dominant_color": "#14233C",
        "content_hash": digest,
        "original": public_url,
        "thumb": public_url,
        "card": public_url,
        "hero": public_url,
        "full": public_url,
    }
    if alt_text is not None:
        variants["alt_text"] = alt_text
    return svg_key, variants, len(clean_bytes)


def _is_svg_payload(raw_bytes: bytes, storage_key: str | None = None, mime: str | None = None) -> bool:
    if mime == "image/svg+xml":
        return True
    if storage_key and storage_key.lower().endswith(".svg"):
        return True
    head = raw_bytes[:512].lstrip().lower()
    return head.startswith(b"<svg") or (head.startswith(b"<?xml") and b"<svg" in head)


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

    max_img_bytes = _effective_max_image_bytes(settings)
    if payload.purpose == "logo" and _is_svg_payload(raw_bytes, storage_key=payload.storage_key):
        try:
            if len(raw_bytes) > max_img_bytes:
                raise AppError(
                    ErrorCode.UPLOAD_INVALID,
                    f"Image exceeds maximum allowed size of {max_img_bytes // (1024 * 1024)} MB.",
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            _svg_key, url_variants, size_bytes = await _process_svg_logo(
                raw_bytes,
                adapters=adapters,
                settings=settings,
                alt_text=payload.alt_text,
            )
        except Exception:
            await _best_effort_delete_keys(adapters, settings.s3_bucket, [payload.storage_key])
            raise
        return GenericMediaCompleteResponse(
            storage_key=payload.storage_key,
            purpose=payload.purpose,
            width=0,
            height=0,
            size_bytes=size_bytes,
            mime="image/svg+xml",
            blurhash="",
            dominant_color="#14233C",
            url_variants=url_variants,
        )

    min_side = (
        128
        if payload.purpose in {"logo", "signature", "profile_photo", "addon_photo"}
        else 640
    )
    try:
        processed = await process_image_to_storage(
            raw_bytes,
            prefix_key=f"media/{payload.purpose}/{new_uuid7()}",
            storage=adapters.storage,
            bucket=settings.s3_bucket,
            min_long_side=min_side,
            max_bytes=max_img_bytes,
            alt_text=payload.alt_text,
        )
    except Exception:
        await _best_effort_delete_keys(adapters, settings.s3_bucket, [payload.storage_key])
        raise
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
    try:
        raw_bytes = await adapters.storage.get_bytes(bucket=settings.s3_bucket, key=storage_key)
    except (KeyError, ClientError) as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded object not found in storage.",
            details={"storage_key": storage_key},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    max_img_bytes = _effective_max_image_bytes(settings)
    try:
        processed = await process_image_to_storage(
            raw_bytes,
            prefix_key=f"media/addons/{addon.id}",
            storage=adapters.storage,
            bucket=settings.s3_bucket,
            min_long_side=320,
            max_bytes=max_img_bytes,
            alt_text=alt_text,
        )
    except Exception:
        await _best_effort_delete_keys(adapters, settings.s3_bucket, [storage_key])
        raise

    before_url = addon.photo_url
    addon.photo_url = str(processed.url_variants["card"])
    await EntityPublishingService.sync_published_snapshot(
        db,
        entity_type="addon",
        entity_id=str(addon.id),
        snapshot=_addon_snapshot(addon),
        actor=actor,
    )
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
    await invalidate_caches(
        redis, exact_keys=["catalog:addons"], prefixes=["venue:", "venues:list:"]
    )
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


async def upload_admin_media_direct(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    settings: Settings,
    *,
    staff: StaffContext,
    raw_bytes: bytes,
    filename: str | None,
    content_type: str | None,
    purpose: MediaPurpose,
    venue_id: uuid.UUID | None = None,
    addon_id: uuid.UUID | None = None,
    kind: MediaKind = MediaKind.PHOTO,
    caption: str | None = None,
    alt_text: str | None = None,
    is_cover: bool = False,
    ip: str | None = None,
    request_id: str | None = None,
) -> AdminMediaUploadResponse:
    """Single-hop multipart upload for admin media (venues, add-ons, logos, signatures, CMS)."""
    if venue_id is not None:
        if not staff.has_permission(PermissionCode.VENUES_EDIT):
            raise AppError(
                ErrorCode.FORBIDDEN,
                "Editing venue media requires venues.edit permission.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        staff.assert_venue_access(venue_id)
    if addon_id is not None and not staff.has_permission(PermissionCode.CATALOG_EDIT):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Editing add-on media requires catalog.edit permission.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    if len(raw_bytes) == 0:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded file is empty.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    mime = _normalize_mime(content_type, filename)
    allowed_mimes = _allowed_mimes_for_purpose(purpose)
    if mime not in allowed_mimes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"Unsupported MIME type '{mime}' for purpose '{purpose}'.",
            details={"mime": mime, "allowed": sorted(allowed_mimes)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    is_video = mime in ALLOWED_VIDEO_MIMES or (
        purpose == "venue_video" and kind == MediaKind.VIDEO
    )
    max_bytes = MAX_VIDEO_BYTES if is_video else _effective_max_image_bytes(settings)
    if len(raw_bytes) > max_bytes:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"File size exceeds limit ({max_bytes // (1024 * 1024)} MB).",
            details={"size_bytes": len(raw_bytes), "max_bytes": max_bytes},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    venue: Venue | None = None
    if venue_id is not None:
        venue = (
            await db.execute(
                select(Venue).where(Venue.id == venue_id, Venue.archived_at.is_(None))
            )
        ).scalar_one_or_none()
        if venue is None:
            raise AppError(
                ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND
            )

    addon: Addon | None = None
    if addon_id is not None:
        addon = (
            await db.execute(
                select(Addon).where(Addon.id == addon_id, Addon.archived_at.is_(None))
            )
        ).scalar_one_or_none()
        if addon is None:
            raise AppError(
                ErrorCode.NOT_FOUND, "Add-on not found.", status_code=status.HTTP_404_NOT_FOUND
            )

    safe_name = _safe_filename(filename or "upload.bin")
    upload_id = new_uuid7()
    storage_key = f"uploads/{purpose}/{upload_id}/{safe_name}"

    width: int | None = None
    height: int | None = None
    size_bytes = len(raw_bytes)
    result_mime = mime
    blurhash_str: str | None = None
    dominant_color: str | None = None
    url_variants: dict[str, Any]
    public_url: str

    if is_video:
        public_url = await adapters.storage.put_bytes(
            bucket=settings.s3_bucket,
            key=storage_key,
            data=raw_bytes,
            content_type=mime,
        )
        url_variants = {"status": "ready", "url": public_url}
        if alt_text is not None:
            url_variants["alt_text"] = alt_text
    elif purpose == "logo" and mime == "image/svg+xml":
        storage_key, url_variants, size_bytes = await _process_svg_logo(
            raw_bytes, adapters=adapters, settings=settings, alt_text=alt_text
        )
        public_url = str(url_variants["original"])
        width = 0
        height = 0
        dominant_color = "#14233C"
    else:
        if venue_id is not None:
            min_side = MIN_PHOTO_LONG_SIDE if kind == MediaKind.PHOTO else 320
        elif addon_id is not None:
            min_side = 320
        elif purpose == "venue_photo":
            min_side = MIN_PHOTO_LONG_SIDE
        elif purpose in {"logo", "signature", "profile_photo", "addon_photo"}:
            min_side = 128
        else:
            min_side = 640

        prefix_key = (
            f"media/venues/{venue_id}/{upload_id}"
            if venue_id is not None
            else (
                f"media/addons/{addon_id}"
                if addon_id is not None
                else f"media/{purpose}/{upload_id}"
            )
        )
        processed = await process_image_to_storage(
            raw_bytes,
            prefix_key=prefix_key,
            storage=adapters.storage,
            bucket=settings.s3_bucket,
            min_long_side=min_side,
            max_bytes=max_bytes,
            alt_text=alt_text,
        )
        width = processed.width
        height = processed.height
        size_bytes = processed.size_bytes
        result_mime = processed.mime
        blurhash_str = processed.blurhash_str
        dominant_color = processed.dominant_color
        url_variants = dict(processed.url_variants)
        public_url = str(
            url_variants.get("hero")
            or url_variants.get("card")
            or url_variants.get("full")
            or ""
        )
        await adapters.storage.put_bytes(
            bucket=settings.s3_bucket,
            key=storage_key,
            data=raw_bytes,
            content_type=mime,
        )

    if venue is not None:
        max_order = (
            await db.execute(
                select(func.coalesce(func.max(VenueMedia.sort_order), -1)).where(
                    VenueMedia.venue_id == venue.id, VenueMedia.archived_at.is_(None)
                )
            )
        ).scalar_one()
        next_order = int(max_order) + 1
        effective_cover = bool(is_cover and kind == MediaKind.PHOTO)
        if effective_cover:
            await db.execute(
                update(VenueMedia)
                .where(VenueMedia.venue_id == venue.id)
                .values(is_cover=False)
            )
        media = VenueMedia(
            venue_id=venue.id,
            storage_key=storage_key,
            url_variants=url_variants,
            caption=caption,
            sort_order=next_order,
            is_cover=effective_cover,
            kind=kind.value,
            blurhash=blurhash_str,
            mime=result_mime,
            size_bytes=size_bytes,
            width=width,
            height=height,
        )
        db.add(media)
        await db.flush()
        media_read = venue_media_to_read(media)
        await audit_service.log(
            db,
            staff.user,
            "venue_media.create",
            "venue_media",
            media.id,
            after=media_read.model_dump(mode="json"),
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(
            redis,
            exact_keys=["venues:list", f"venue:{venue.slug}"],
            prefixes=["venues:list:"],
        )
        chosen = str(url_variants.get("hero") or url_variants.get("url") or public_url)
        return AdminMediaUploadResponse(
            id=media.id,
            public_url=chosen,
            url=chosen,
            storage_key=storage_key,
            purpose=purpose,
            mime=result_mime,
            size_bytes=size_bytes,
            width=width,
            height=height,
            blurhash=blurhash_str,
            dominant_color=dominant_color,
            url_variants=url_variants,
            venue_media=media_read,
        )

    if addon is not None:
        before_url = addon.photo_url
        chosen = str(url_variants.get("card") or public_url)
        addon.photo_url = chosen
        await EntityPublishingService.sync_published_snapshot(
            db,
            entity_type="addon",
            entity_id=str(addon.id),
            snapshot=_addon_snapshot(addon),
            actor=staff.user,
        )
        await audit_service.log(
            db,
            staff.user,
            "addon.photo_update",
            "addon",
            addon.id,
            before={"photo_url": before_url},
            after={"photo_url": addon.photo_url},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(
            redis, exact_keys=["catalog:addons"], prefixes=["venue:", "venues:list:"]
        )
        return AdminMediaUploadResponse(
            id=addon.id,
            public_url=chosen,
            url=chosen,
            storage_key=storage_key,
            purpose=purpose,
            mime=result_mime,
            size_bytes=size_bytes,
            width=width,
            height=height,
            blurhash=blurhash_str,
            dominant_color=dominant_color,
            url_variants=url_variants,
        )

    return AdminMediaUploadResponse(
        id=upload_id,
        public_url=public_url,
        url=public_url,
        storage_key=storage_key,
        purpose=purpose,
        mime=result_mime,
        size_bytes=size_bytes,
        width=width,
        height=height,
        blurhash=blurhash_str,
        dominant_color=dominant_color,
        url_variants=url_variants,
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
    adapters: AdapterRegistry | None = None,
    settings: Settings | None = None,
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

    keys_to_delete: list[str | None] = [media.storage_key]
    if settings is not None:
        keys_to_delete.extend(_collect_variant_keys(media.url_variants, settings))

    was_cover = bool(media.is_cover)
    before = venue_media_to_read(media).model_dump(mode="json")
    await db.execute(delete(VenueMedia).where(VenueMedia.id == media_id))
    if was_cover:
        replacement = (
            await db.execute(
                select(VenueMedia)
                .where(
                    VenueMedia.venue_id == venue_id,
                    VenueMedia.kind == "photo",
                    VenueMedia.archived_at.is_(None),
                )
                .order_by(VenueMedia.sort_order.asc(), VenueMedia.created_at.asc())
                .limit(1)
            )
        ).scalar_one_or_none()
        if replacement is not None:
            replacement.is_cover = True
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
    if adapters is not None and settings is not None:
        await _best_effort_delete_keys(adapters, settings.s3_bucket, keys_to_delete)
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    return {"status": "DELETED", "media_id": str(media_id)}
