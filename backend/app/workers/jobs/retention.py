"""Retention cleanup job: purges old customiser history, expired idempotency keys, OTPs, and stream tokens."""

import json
import time
from collections.abc import Awaitable
from datetime import UTC, datetime, timedelta
from typing import Any, cast

from redis.asyncio import Redis
from sqlalchemy import delete
from sqlalchemy.engine import CursorResult
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session_factory
from app.core.logging import get_logger
from app.core.models.content import CustomiserRequest
from app.core.models.system import IdempotencyKey
from app.core.redis import get_redis_client
from app.core.time import ensure_utc, utc_now
from app.modules.realtime.service import (
    HISTORY_LIST_KEY,
    HISTORY_TTL_SECONDS,
    STREAM_TOKEN_INDEX_KEY,
)
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric

logger = get_logger("app.workers.jobs.retention")

CUSTOMISER_RETENTION_DAYS = 30


async def execute_retention_cleanup(
    db: AsyncSession,
    redis: Redis,
    *,
    now_utc: datetime | None = None,
) -> dict[str, int]:
    """Delete expired transient records cleanly across Postgres and Redis."""
    now = ensure_utc(now_utc) if now_utc else utc_now()
    customiser_cutoff = now - timedelta(days=CUSTOMISER_RETENTION_DAYS)

    res_cust = await db.execute(
        delete(CustomiserRequest).where(CustomiserRequest.created_at < customiser_cutoff)
    )
    res_idem = await db.execute(
        delete(IdempotencyKey).where(IdempotencyKey.expires_at < now)
    )
    await db.commit()

    # Sweep expired realtime stream tokens tracked in index
    stale_tokens = await redis.zrangebyscore(STREAM_TOKEN_INDEX_KEY, "-inf", now.timestamp())
    expired_tokens_cleaned = 0
    if stale_tokens:
        for tok_key in stale_tokens:
            expired_tokens_cleaned += int(await redis.delete(str(tok_key)))
        await redis.zremrangebyscore(STREAM_TOKEN_INDEX_KEY, "-inf", now.timestamp())

    # Sweep any stale OTP keys missing TTL (defensive)
    otp_cleaned = 0
    async for otp_key in redis.scan_iter(match="otp:*", count=200):
        ttl = await redis.ttl(otp_key)
        if ttl == -1:
            await redis.delete(otp_key)
            otp_cleaned += 1

    # Prune SSE replay ring buffer events older than HISTORY_TTL_SECONDS
    history_trimmed = 0
    raw_events = await cast(Awaitable[list[str]], redis.lrange(HISTORY_LIST_KEY, 0, -1))
    if raw_events:
        cutoff_dt = now - timedelta(seconds=HISTORY_TTL_SECONDS)
        kept: list[str] = []
        for raw in raw_events:
            try:
                parsed = json.loads(raw)
                occ = datetime.fromisoformat(str(parsed.get("occurred_at")))
                if ensure_utc(occ) >= cutoff_dt:
                    kept.append(raw)
                else:
                    history_trimmed += 1
            except Exception:
                history_trimmed += 1
        if history_trimmed > 0:
            await redis.delete(HISTORY_LIST_KEY)
            if kept:
                # Preserve order
                await cast(Awaitable[int], redis.rpush(HISTORY_LIST_KEY, *kept))
                await redis.expire(HISTORY_LIST_KEY, HISTORY_TTL_SECONDS)

    c_res: CursorResult[Any] = res_cust  # type: ignore[assignment]
    i_res: CursorResult[Any] = res_idem  # type: ignore[assignment]
    counts = {
        "customiser_deleted": int(c_res.rowcount or 0),
        "idempotency_deleted": int(i_res.rowcount or 0),
        "stream_tokens_cleaned": expired_tokens_cleaned,
        "otp_cleaned": otp_cleaned,
        "stream_history_trimmed": history_trimmed,
    }
    logger.info("retention_cleanup_complete", **counts)
    return counts


async def run_retention_cleanup_job(ctx: dict[Any, Any]) -> dict[str, int]:
    _ = ctx
    t0 = time.monotonic()
    redis = get_redis_client()
    factory = get_session_factory()
    try:
        async with factory() as db:
            result = await execute_retention_cleanup(db, redis)
        await record_job_metric(
            redis, "run_retention_cleanup_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return result
    except Exception as exc:
        await record_job_metric(
            redis, "run_retention_cleanup_job", succeeded=False, duration_ms=elapsed_ms(t0)
        )
        await push_dead_letter(
            redis,
            job_id="cron:retention",
            job_name="run_retention_cleanup_job",
            error=str(exc),
            attempts=1,
            payload={},
        )
        raise


_ = UTC
