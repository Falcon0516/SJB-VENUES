"""Job execution metrics and dead-letter queue (DLQ) helpers backed by Redis."""

import json
import time
from collections.abc import Awaitable
from typing import Any, cast

from redis.asyncio import Redis

from app.core.time import utc_now

METRICS_HASH_KEY = "jobs:metrics:summary"
DLQ_LIST_KEY = "jobs:dlq"
DLQ_MAX_ENTRIES = 200


async def record_job_metric(
    redis: Redis,
    job_name: str,
    *,
    succeeded: bool,
    duration_ms: int,
) -> None:
    await cast(Awaitable[int], redis.hincrby(METRICS_HASH_KEY, "total_run", 1))
    await cast(
        Awaitable[int],
        redis.hincrby(
            METRICS_HASH_KEY,
            "total_succeeded" if succeeded else "total_failed",
            1,
        ),
    )
    await cast(Awaitable[int], redis.hincrby(METRICS_HASH_KEY, f"{job_name}:run", 1))
    await cast(
        Awaitable[int],
        redis.hincrby(
            METRICS_HASH_KEY,
            f"{job_name}:{'succeeded' if succeeded else 'failed'}",
            1,
        ),
    )
    await cast(
        Awaitable[int],
        redis.hset(METRICS_HASH_KEY, f"{job_name}:last_duration_ms", str(duration_ms)),
    )
    await cast(
        Awaitable[int],
        redis.hset(METRICS_HASH_KEY, f"{job_name}:last_run_at", utc_now().isoformat()),
    )


async def push_dead_letter(
    redis: Redis,
    *,
    job_id: str,
    job_name: str,
    error: str,
    attempts: int,
    payload: dict[str, Any] | None = None,
) -> None:
    entry = {
        "job_id": job_id,
        "job_name": job_name,
        "error": error[:1000],
        "attempts": attempts,
        "failed_at": utc_now().isoformat(),
        "payload": payload or {},
    }
    await cast(Awaitable[int], redis.lpush(DLQ_LIST_KEY, json.dumps(entry, default=str)))
    await cast(Awaitable[bool], redis.ltrim(DLQ_LIST_KEY, 0, DLQ_MAX_ENTRIES - 1))


def elapsed_ms(start_monotonic: float) -> int:
    return max(0, int((time.monotonic() - start_monotonic) * 1000))
