"""Redis async client lifecycle and health checks."""

from functools import lru_cache
from typing import cast

from redis.asyncio import Redis

from app.core.config import get_settings


@lru_cache(maxsize=1)
def get_redis_client() -> Redis:
    """Return shared async Redis client."""
    settings = get_settings()
    return cast(Redis, Redis.from_url(settings.redis_url, decode_responses=True))


async def get_redis() -> Redis:
    return get_redis_client()


async def close_redis() -> None:
    client = get_redis_client()
    await client.aclose()
    get_redis_client.cache_clear()


async def check_redis_health() -> bool:
    try:
        client = get_redis_client()
        return bool(await client.ping())
    except Exception:
        return False
