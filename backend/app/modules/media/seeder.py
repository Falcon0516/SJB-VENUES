"""Idempotent media seeder uploading assets_src/ through the real media pipeline."""

import json
from pathlib import Path
from typing import Any

from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.storage import StorageAdapter
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.logging import get_logger
from app.core.models.venues import Addon, Venue, VenueMedia
from app.core.publishing import invalidate_caches
from app.modules.media.processor import process_image_to_storage

logger = get_logger("app.modules.media.seeder")


async def seed_media_from_manifest(
    db: AsyncSession,
    *,
    storage: StorageAdapter,
    settings: Settings,
    assets_dir: Path,
    redis: Redis | None = None,
    force: bool = False,
) -> dict[str, int]:
    """Read assets_src/manifest.json and upload venue & add-on images through the media pipeline."""
    manifest_path = assets_dir / "manifest.json"
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Asset manifest not found at {manifest_path}")

    manifest: dict[str, Any] = json.loads(manifest_path.read_text(encoding="utf-8"))
    venues_by_slug = {
        v.slug: v
        for v in (await db.execute(select(Venue).where(Venue.archived_at.is_(None)))).scalars().all()
    }
    addons_by_slug = {
        a.slug: a
        for a in (await db.execute(select(Addon).where(Addon.archived_at.is_(None)))).scalars().all()
    }

    venues_uploaded = 0
    addons_uploaded = 0

    for item in manifest.get("venues", []):
        venue = venues_by_slug.get(str(item["venue_slug"]))
        if venue is None:
            continue
        asset_id = str(item["asset_id"])
        source_key = f"seed/sources/venues/{asset_id}.webp"

        existing = (
            await db.execute(
                select(VenueMedia).where(
                    VenueMedia.venue_id == venue.id,
                    VenueMedia.storage_key == source_key,
                    VenueMedia.archived_at.is_(None),
                )
            )
        ).scalar_one_or_none()
        if (
            existing is not None
            and not force
            and isinstance(existing.url_variants, dict)
            and existing.url_variants.get("status") == "ready"
        ):
            continue

        file_path = assets_dir / str(item["full"]["path"])
        raw_bytes = file_path.read_bytes()
        await storage.put_bytes(
            bucket=settings.s3_bucket,
            key=source_key,
            data=raw_bytes,
            content_type="image/webp",
        )

        media_id = existing.id if existing is not None else new_uuid7()
        processed = await process_image_to_storage(
            raw_bytes,
            prefix_key=f"media/venues/{venue.id}/{media_id}",
            storage=storage,
            bucket=settings.s3_bucket,
            min_long_side=1200,
            alt_text=str(item.get("alt_text", "")),
        )

        if existing is None:
            existing = VenueMedia(
                id=media_id,
                venue_id=venue.id,
                storage_key=source_key,
                url_variants=processed.url_variants,
                blurhash=processed.blurhash_str,
                caption=str(item.get("caption", "")),
                sort_order=int(item.get("sort_order", 0)),
                is_cover=bool(item.get("is_cover", False)),
                kind=str(item.get("kind", "photo")),
                mime=processed.mime,
                size_bytes=processed.size_bytes,
                width=processed.width,
                height=processed.height,
            )
            db.add(existing)
        else:
            existing.url_variants = processed.url_variants
            existing.blurhash = processed.blurhash_str
            existing.caption = str(item.get("caption", ""))
            existing.sort_order = int(item.get("sort_order", 0))
            existing.is_cover = bool(item.get("is_cover", False))
            existing.mime = processed.mime
            existing.size_bytes = processed.size_bytes
            existing.width = processed.width
            existing.height = processed.height
        venues_uploaded += 1

    for item in manifest.get("addons", []):
        addon = addons_by_slug.get(str(item["addon_slug"]))
        if addon is None:
            continue
        if addon.photo_url and not force:
            continue
        file_path = assets_dir / str(item["full"]["path"])
        raw_bytes = file_path.read_bytes()
        source_key = f"seed/sources/addons/{item['asset_id']}.webp"
        await storage.put_bytes(
            bucket=settings.s3_bucket,
            key=source_key,
            data=raw_bytes,
            content_type="image/webp",
        )
        processed = await process_image_to_storage(
            raw_bytes,
            prefix_key=f"media/addons/{addon.id}",
            storage=storage,
            bucket=settings.s3_bucket,
            min_long_side=320,
            alt_text=str(item.get("alt_text", "")),
        )
        addon.photo_url = str(processed.url_variants["card"])
        addons_uploaded += 1

    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list", "catalog:addons"], prefixes=["venues:list:", "venue:"])
    logger.info(
        "seed_media_complete",
        venues_uploaded=venues_uploaded,
        addons_uploaded=addons_uploaded,
    )
    return {"venues_uploaded": venues_uploaded, "addons_uploaded": addons_uploaded}
