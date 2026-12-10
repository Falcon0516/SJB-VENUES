"""Idempotent full database and media seed CLI (`--profile demo|empty`)."""

import argparse
import asyncio
import importlib.util
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.adapters.registry import get_adapters  # noqa: E402
from app.core.config import get_settings  # noqa: E402
from app.core.database import get_engine, get_session_factory  # noqa: E402
from app.core.logging import configure_logging, get_logger  # noqa: E402
from app.core.redis import close_redis, get_redis_client  # noqa: E402
from app.core.seed import run_seed_min  # noqa: E402
from scripts.seed_bookings import run_seed_bookings  # noqa: E402
from scripts.seed_catalog import run_seed_catalog  # noqa: E402

logger = get_logger("scripts.seed")


def _find_assets_dir() -> Path | None:
    candidates = [
        Path("/assets_src"),
        BACKEND_DIR.parent / "assets_src",
    ]
    for path in candidates:
        if (path / "manifest.json").is_file():
            return path
    return None


def _find_seed_media_tool() -> Path | None:
    candidates = [
        Path("/tools/seed_media.py"),
        BACKEND_DIR.parent / "tools" / "seed_media.py",
    ]
    for path in candidates:
        if path.is_file():
            return path
    return None


async def run_full_seed(*, profile: str = "demo", skip_media: bool = False) -> None:
    settings = get_settings()
    adapters = get_adapters()
    redis = get_redis_client()
    factory = get_session_factory()

    async with factory() as db:
        await run_seed_min(db)
        venues = await run_seed_catalog(db)
        logger.info("catalog_seeded", venue_count=len(venues))

        if not skip_media:
            assets_dir = _find_assets_dir()
            if assets_dir is not None:
                tool_path = _find_seed_media_tool()
                if tool_path is not None:
                    spec = importlib.util.spec_from_file_location("seed_media_tool", tool_path)
                    assert spec is not None and spec.loader is not None
                    mod = importlib.util.module_from_spec(spec)
                    spec.loader.exec_module(mod)
                    media_stats = await mod.run_seed_media(
                        db=db,
                        storage=adapters.storage,
                        settings=settings,
                        assets_dir=assets_dir,
                        redis=redis,
                    )
                else:
                    from app.modules.media.seeder import seed_media_from_manifest

                    media_stats = await seed_media_from_manifest(
                        db,
                        storage=adapters.storage,
                        settings=settings,
                        assets_dir=assets_dir,
                        redis=redis,
                    )
                logger.info("media_seeded", **media_stats)
            else:
                logger.warning(
                    "assets_src_not_found_skipping_media",
                    hint="Mount ../assets_src:/assets_src or run python tools/seed_media.py from repo root.",
                )

        if profile == "demo":
            booking_stats = await run_seed_bookings(db)
            logger.info("demo_bookings_seeded", **booking_stats)

    await close_redis()
    await get_engine().dispose()
    logger.info("seed_complete", profile=profile)


def main() -> None:
    parser = argparse.ArgumentParser(description="Seed SJB Venue Hub database and media.")
    parser.add_argument(
        "--profile",
        choices=("demo", "empty"),
        default="demo",
        help="demo creates configuration + realistic bookings; empty creates configuration only.",
    )
    parser.add_argument(
        "--skip-media",
        action="store_true",
        help="Skip uploading bundled assets_src images to object storage.",
    )
    args = parser.parse_args()
    configure_logging()
    asyncio.run(run_full_seed(profile=args.profile, skip_media=args.skip_media))


if __name__ == "__main__":
    main()
