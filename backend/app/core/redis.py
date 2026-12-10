"""Redis async client lifecycle and health checks."""

import asyncio
from typing import cast

from redis.asyncio import Redis

from app.core.config import get_settings

_loop_clients: dict[int, tuple[asyncio.AbstractEventLoop, Redis]] = {}
_sync_client: Redis | None = None


def _prune_closed_loops() -> None:
    stale_keys = [key for key, (loop, _client) in _loop_clients.items() if loop.is_closed()]
    for key in stale_keys:
        _loop_clients.pop(key, None)


def clear_redis_client_cache() -> None:
    """Reset cached Redis clients across loops."""
    global _sync_client
    _loop_clients.clear()
    _sync_client = None


def get_redis_client() -> Redis:
    """Return shared async Redis client scoped safely to the active running event loop."""
    global _sync_client
    settings = get_settings()
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        if _sync_client is None:
            _sync_client = cast(Redis, Redis.from_url(settings.redis_url, decode_responses=True))
        return _sync_client

    _prune_closed_loops()
    key = id(loop)
    cached = _loop_clients.get(key)
    if cached is not None and cached[0] is loop:
        return cached[1]
    client = cast(Redis, Redis.from_url(settings.redis_url, decode_responses=True))
    _loop_clients[key] = (loop, client)
    return client


# Preserve compatibility for any callers invoking `.cache_clear()` on get_redis_client.
get_redis_client.cache_clear = clear_redis_client_cache  # type: ignore[attr-defined]


async def get_redis() -> Redis:
    return get_redis_client()


async def close_redis() -> None:
    try:
        loop = asyncio.get_running_loop()
        cached = _loop_clients.pop(id(loop), None)
        if cached is not None:
            await cached[1].aclose()
    except RuntimeError:
        pass
    if _sync_client is not None:
        await _sync_client.aclose()
    clear_redis_client_cache()


async def check_redis_health() -> bool:
    try:
        client = get_redis_client()
        return bool(await client.ping())
    except Exception:
        return False
