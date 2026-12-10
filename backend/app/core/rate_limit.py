"""Atomic Redis token-bucket rate limiter."""

import time
from collections.abc import Callable, Coroutine
from typing import Any

from fastapi import Depends, Request, status
from redis.asyncio import Redis

from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.core.redis import get_redis

_TOKEN_BUCKET_LUA = """
local key = KEYS[1]
local capacity = tonumber(ARGV[1])
local refill_rate = tonumber(ARGV[2])
local now = tonumber(ARGV[3])
local requested = tonumber(ARGV[4])

local data = redis.call("HMGET", key, "tokens", "last_refill")
local tokens = tonumber(data[1])
local last_refill = tonumber(data[2])

if tokens == nil then
  tokens = capacity
  last_refill = now
else
  local elapsed = math.max(0, now - last_refill)
  tokens = math.min(capacity, tokens + (elapsed * refill_rate))
  last_refill = now
end

local allowed = 0
local retry_after = 0
if tokens >= requested then
  tokens = tokens - requested
  allowed = 1
else
  retry_after = math.ceil((requested - tokens) / refill_rate)
end

local ttl = math.ceil((capacity / refill_rate) * 2)
redis.call("HMSET", key, "tokens", tokens, "last_refill", last_refill)
redis.call("EXPIRE", key, math.max(ttl, 60))

return {allowed, retry_after, math.floor(tokens)}
"""


async def consume_rate_limit(
    redis: Redis,
    *,
    bucket_key: str,
    capacity: int,
    refill_per_second: float,
    tokens: int = 1,
) -> None:
    """Consume tokens from Redis token bucket or raise RATE_LIMITED."""
    now = time.time()
    result = await redis.eval(  # type: ignore[misc]
        _TOKEN_BUCKET_LUA,
        1,
        f"rl:{bucket_key}",
        str(capacity),
        str(refill_per_second),
        str(now),
        str(tokens),
    )
    allowed, retry_after, _remaining = int(result[0]), int(result[1]), int(result[2])
    if allowed == 0:
        raise AppError(
            ErrorCode.RATE_LIMITED,
            "Too many requests. Please wait before trying again.",
            details={"retry_after_seconds": max(1, retry_after)},
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            headers={"Retry-After": str(max(1, retry_after))},
        )


def rate_limit_ip(
    prefix: str,
    *,
    capacity: int,
    refill_per_second: float,
) -> Callable[[Request, Redis], Coroutine[Any, Any, None]]:
    """FastAPI dependency enforcing an IP-scoped Redis token bucket."""

    async def _dependency(
        request: Request,
        redis: Redis = Depends(get_redis),
    ) -> None:
        client_ip = getattr(request.state, "client_ip", None) or (
            request.client.host if request.client else "unknown"
        )
        await consume_rate_limit(
            redis,
            bucket_key=f"{prefix}:ip:{client_ip}",
            capacity=capacity,
            refill_per_second=refill_per_second,
        )

    return _dependency
