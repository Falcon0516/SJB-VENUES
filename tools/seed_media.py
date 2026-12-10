"""Upload bundled venue and add-on images from assets_src/ through the real media pipeline."""

import argparse
import asyncio
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[1]
BACKEND_DIR = REPO_ROOT / "backend"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.adapters.storage import S3StorageAdapter, StorageAdapter  # noqa: E402
from app.core.config import Settings, get_settings  # noqa: E402
from app.core.database import get_engine, get_session_factory  # noqa: E402
from app.core.logging import configure_logging, get_logger  # noqa: E402
from app.core.redis import close_redis, get_redis_client  # noqa: E402
from app.modules.media.seeder import seed_media_from_manifest  # noqa: E402

logger = get_logger("tools.seed_media")


async def run_seed_media(
    *,
    db: Any | None = None,
    storage: StorageAdapter | None = None,
    settings: Settings | None = None,
    assets_dir: Path | None = None,
    redis: Any | None = None,
    force: bool = False,
) -> dict[str, int]:
    cfg = settings or get_settings()
    store = storage or S3StorageAdapter(cfg)
    src_dir = assets_dir or (
        Path("/assets_src") if Path("/assets_src").is_dir() else REPO_ROOT / "assets_src"
    )

    if db is not None:
        return await seed_media_from_manifest(
            db,
            storage=store,
            settings=cfg,
            assets_dir=src_dir,
            redis=redis,
            force=force,
        )

    factory = get_session_factory()
    async with factory() as session:
        stats = await seed_media_from_manifest(
            session,
            storage=store,
            settings=cfg,
            assets_dir=src_dir,
            redis=redis,
            force=force,
        )
    return stats


async def _cli_main(args: argparse.Namespace) -> None:
    configure_logging()
    base_settings = get_settings()
    overrides: dict[str, Any] = {}
    if args.database_url:
        overrides["database_url"] = args.database_url
    if args.s3_endpoint:
        overrides["s3_endpoint"] = args.s3_endpoint
    if args.redis_url:
        overrides["redis_url"] = args.redis_url
    settings = base_settings.model_copy(update=overrides) if overrides else base_settings

    redis = None
    try:
        redis = get_redis_client()
        await redis.ping()
    except Exception:
        redis = None

    stats = await run_seed_media(
        settings=settings,
        assets_dir=Path(args.assets_dir) if args.assets_dir else None,
        redis=redis,
        force=args.force,
    )
    logger.info("tools_seed_media_finished", **stats)
    await close_redis()
    await get_engine().dispose()


def main() -> None:
    parser = argparse.ArgumentParser(description="Seed bundled venue and add-on media through pipeline.")
    parser.add_argument("--assets-dir", default="", help="Path to assets_src directory.")
    parser.add_argument("--database-url", default="", help="Optional database URL override.")
    parser.add_argument("--s3-endpoint", default="", help="Optional MinIO/S3 endpoint override.")
    parser.add_argument("--redis-url", default="", help="Optional Redis URL override.")
    parser.add_argument("--force", action="store_true", help="Re-upload even if already seeded.")
    args = parser.parse_args()
    asyncio.run(_cli_main(args))


if __name__ == "__main__":
    main()
