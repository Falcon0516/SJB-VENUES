"""Venue media WebP variant resizing and blurhash background job."""

import asyncio
import io
import time
import uuid
from typing import Any

import blurhash
from PIL import Image
from sqlalchemy import select

from app.adapters.registry import get_adapters
from app.core.config import get_settings
from app.core.database import get_session_factory
from app.core.logging import get_logger
from app.core.models.venues import VenueMedia
from app.core.redis import get_redis_client
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric

logger = get_logger("app.workers.jobs.images")

VARIANT_WIDTHS: dict[str, int] = {
    "thumb": 320,
    "card": 640,
    "hero": 1280,
    "full": 1920,
}


def _generate_variants_sync(raw_bytes: bytes) -> tuple[dict[str, bytes], str, int, int]:
    with Image.open(io.BytesIO(raw_bytes)) as img:
        rgb = img.convert("RGB")
        orig_w, orig_h = rgb.size
        bh_thumb = rgb.copy()
        bh_thumb.thumbnail((32, 32))
        bh_hash = str(blurhash.encode(bh_thumb, x_components=4, y_components=3))

        variants: dict[str, bytes] = {}
        for name, target_w in VARIANT_WIDTHS.items():
            copy_img = rgb.copy()
            if copy_img.width > target_w:
                copy_img.thumbnail((target_w, target_w * 4), Image.Resampling.LANCZOS)
            out = io.BytesIO()
            copy_img.save(out, format="WEBP", quality=82, method=4)
            variants[name] = out.getvalue()
        return variants, bh_hash, orig_w, orig_h


async def process_venue_media_variants_job(ctx: dict[Any, Any], media_id: str) -> dict[str, Any]:
    _ = ctx
    t0 = time.monotonic()
    settings = get_settings()
    redis = get_redis_client()
    adapters = get_adapters()
    factory = get_session_factory()

    try:
        m_uuid = uuid.UUID(media_id)
        async with factory() as db:
            media = (
                await db.execute(select(VenueMedia).where(VenueMedia.id == m_uuid))
            ).scalar_one_or_none()
            if media is None or not media.storage_key:
                return {"status": "skipped", "reason": "missing_media"}

            raw_bytes = await adapters.storage.get_bytes(
                bucket=settings.s3_bucket, key=media.storage_key
            )
            variant_bytes, bh_hash, orig_w, orig_h = await asyncio.to_thread(
                _generate_variants_sync, raw_bytes
            )

            base_key = media.storage_key.rsplit(".", 1)[0]
            url_variants: dict[str, str] = {}
            for name, data in variant_bytes.items():
                var_key = f"{base_key}_{name}.webp"
                url = await adapters.storage.put_bytes(
                    bucket=settings.s3_bucket,
                    key=var_key,
                    data=data,
                    content_type="image/webp",
                )
                url_variants[name] = url

            media.url_variants = url_variants
            media.blurhash = bh_hash
            media.width = orig_w
            media.height = orig_h
            await db.commit()

        await record_job_metric(
            redis, "process_venue_media_variants_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return {"status": "ok", "variants": list(url_variants.keys())}
    except Exception as exc:
        await record_job_metric(
            redis, "process_venue_media_variants_job", succeeded=False, duration_ms=elapsed_ms(t0)
        )
        await push_dead_letter(
            redis,
            job_id=media_id,
            job_name="process_venue_media_variants_job",
            error=str(exc),
            attempts=1,
            payload={"media_id": media_id},
        )
        raise
