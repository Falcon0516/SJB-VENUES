"""ARQ background job and direct processor for venue media variant generation."""

import uuid
from typing import Any

from arq import Retry, create_pool
from arq.connections import RedisSettings
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_session_factory
from app.core.enums import MediaKind
from app.core.logging import get_logger
from app.core.models.venues import Venue, VenueMedia
from app.core.publishing import invalidate_caches
from app.core.redis import get_redis_client
from app.modules.media.processor import MIN_PHOTO_LONG_SIDE, process_image_to_storage

logger = get_logger("app.modules.media.tasks")

MAX_MEDIA_JOB_TRIES = 3


async def process_venue_media_record(
    db: AsyncSession,
    *,
    media: VenueMedia,
    adapters: AdapterRegistry,
    settings: Settings,
) -> VenueMedia:
    """Fetch source upload from storage, generate variants + blurhash, and update VenueMedia."""
    if not media.storage_key:
        return media

    raw_bytes = await adapters.storage.get_bytes(
        bucket=settings.s3_bucket, key=media.storage_key
    )
    min_long = MIN_PHOTO_LONG_SIDE if media.kind == MediaKind.PHOTO.value else 320
    alt_text = media.url_variants.get("alt_text") if isinstance(media.url_variants, dict) else None
    processed = await process_image_to_storage(
        raw_bytes,
        prefix_key=f"media/venues/{media.venue_id}/{media.id}",
        storage=adapters.storage,
        bucket=settings.s3_bucket,
        min_long_side=min_long,
        alt_text=str(alt_text) if alt_text is not None else None,
    )
    media.width = processed.width
    media.height = processed.height
    media.size_bytes = processed.size_bytes
    media.mime = processed.mime
    media.blurhash = processed.blurhash_str
    media.url_variants = processed.url_variants
    await db.flush()
    return media


async def process_media_job(ctx: dict[str, Any], media_id: str) -> dict[str, Any]:
    """ARQ worker job processing an uploaded VenueMedia asset with automatic retries."""
    job_try = int(ctx.get("job_try", 1))
    settings: Settings = ctx.get("settings") or get_settings()
    adapters: AdapterRegistry = ctx.get("adapters") or get_adapters()

    mid = uuid.UUID(media_id)
    factory = get_session_factory()
    async with factory() as db:
        media = (
            await db.execute(
                select(VenueMedia).where(VenueMedia.id == mid, VenueMedia.archived_at.is_(None))
            )
        ).scalar_one_or_none()
        if media is None:
            return {"status": "missing", "media_id": media_id}

        try:
            await process_venue_media_record(
                db, media=media, adapters=adapters, settings=settings
            )
            venue = (
                await db.execute(select(Venue).where(Venue.id == media.venue_id))
            ).scalar_one_or_none()
            await db.commit()
            try:
                redis = get_redis_client()
                await invalidate_caches(
                    redis,
                    exact_keys=["venues:list", *([f"venue:{venue.slug}"] if venue else [])],
                    prefixes=["venues:list:"],
                )
            except Exception:
                logger.warning("media_cache_invalidate_failed", media_id=media_id)
            logger.info("media_variants_ready", media_id=media_id, width=media.width, height=media.height)
            return {"status": "ready", "media_id": media_id}
        except Exception as exc:
            await db.rollback()
            existing_variants = dict(media.url_variants) if isinstance(media.url_variants, dict) else {}
            existing_variants["status"] = "failed" if job_try >= MAX_MEDIA_JOB_TRIES else "processing"
            existing_variants["error"] = str(exc)
            media.url_variants = existing_variants
            await db.commit()
            logger.exception("media_processing_failed", media_id=media_id, attempt=job_try)
            if job_try < MAX_MEDIA_JOB_TRIES:
                raise Retry(defer=job_try * 5) from exc
            return {"status": "failed", "media_id": media_id, "error": str(exc)}


async def enqueue_media_job(settings: Settings, media_id: uuid.UUID) -> bool:
    """Enqueue ARQ media variant generation job without failing if worker pool isn't attached."""
    try:
        pool = await create_pool(RedisSettings.from_dsn(settings.redis_url))
        try:
            await pool.enqueue_job("process_media_job", str(media_id))
        finally:
            await pool.aclose()
        return True
    except Exception:
        logger.warning("enqueue_media_job_failed", media_id=str(media_id))
        return False
