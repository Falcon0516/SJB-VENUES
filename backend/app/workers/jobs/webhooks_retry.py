"""Webhook retry worker with exponential backoff and dead-letter queue."""

import json
import time
from collections.abc import Awaitable
from typing import Any, cast

import httpx
from arq import Retry
from redis.asyncio import Redis

from app.core.logging import get_logger
from app.core.redis import get_redis_client
from app.core.time import utc_now
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric

logger = get_logger("app.workers.jobs.webhooks_retry")

WEBHOOK_RETRY_QUEUE_KEY = "webhooks:retry_queue"


async def enqueue_webhook_retry(
    redis: Redis,
    *,
    webhook_id: str,
    target_url: str,
    payload: dict[str, Any],
    headers: dict[str, str] | None = None,
    attempt: int = 1,
) -> None:
    item = {
        "webhook_id": webhook_id,
        "target_url": target_url,
        "payload": payload,
        "headers": headers or {},
        "attempt": attempt,
        "enqueued_at": utc_now().isoformat(),
    }
    await cast(
        Awaitable[int],
        redis.rpush(WEBHOOK_RETRY_QUEUE_KEY, json.dumps(item, default=str)),
    )


async def execute_webhook_retry(
    redis: Redis,
    *,
    record: dict[str, Any],
    max_attempts: int = 5,
    client: httpx.AsyncClient | None = None,
) -> str:
    t0 = time.monotonic()
    webhook_id = str(record.get("webhook_id") or "unknown")
    target_url = str(record.get("target_url") or "")
    payload = record.get("payload") or {}
    headers = record.get("headers") or {}
    attempt = int(record.get("attempt") or 1)

    try:
        if client is not None:
            resp = await client.post(target_url, json=payload, headers=headers)
            resp.raise_for_status()
        else:
            async with httpx.AsyncClient(timeout=10.0) as owned_client:
                resp = await owned_client.post(target_url, json=payload, headers=headers)
                resp.raise_for_status()

        await record_job_metric(
            redis, "retry_failed_webhook_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return "delivered"
    except Exception as exc:
        logger.warning(
            "webhook_retry_attempt_failed",
            webhook_id=webhook_id,
            attempt=attempt,
            error=str(exc),
        )
        if attempt >= max_attempts:
            await record_job_metric(
                redis, "retry_failed_webhook_job", succeeded=False, duration_ms=elapsed_ms(t0)
            )
            await push_dead_letter(
                redis,
                job_id=webhook_id,
                job_name="retry_failed_webhook_job",
                error=str(exc),
                attempts=attempt,
                payload={"target_url": target_url, "payload": payload},
            )
            return "dead_lettered"

        next_record = dict(record)
        next_record["attempt"] = attempt + 1
        await cast(
            Awaitable[int],
            redis.rpush(WEBHOOK_RETRY_QUEUE_KEY, json.dumps(next_record, default=str)),
        )
        return "requeued"


async def retry_failed_webhook_job(
    ctx: dict[Any, Any],
    record: dict[str, Any],
    max_attempts: int = 5,
) -> str:
    job_try = int(ctx.get("job_try", record.get("attempt", 1)))
    redis = get_redis_client()
    t0 = time.monotonic()
    target_url = str(record.get("target_url") or "")
    payload = record.get("payload") or {}
    headers = record.get("headers") or {}
    webhook_id = str(record.get("webhook_id") or "unknown")
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.post(target_url, json=payload, headers=headers)
            resp.raise_for_status()
        await record_job_metric(
            redis, "retry_failed_webhook_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return "delivered"
    except Exception as exc:
        if job_try >= max_attempts:
            await record_job_metric(
                redis, "retry_failed_webhook_job", succeeded=False, duration_ms=elapsed_ms(t0)
            )
            await push_dead_letter(
                redis,
                job_id=webhook_id,
                job_name="retry_failed_webhook_job",
                error=str(exc),
                attempts=job_try,
                payload={"target_url": target_url},
            )
            return "dead_lettered"
        raise Retry(defer=min(3600, (2**job_try) * 15)) from exc


async def sweep_webhook_retries_job(ctx: dict[Any, Any]) -> int:
    _ = ctx
    redis = get_redis_client()
    processed = 0
    for _ in range(25):
        raw = await cast(Awaitable[str | None], redis.lpop(WEBHOOK_RETRY_QUEUE_KEY))
        if raw is None:
            break
        try:
            record = json.loads(raw)
        except json.JSONDecodeError:
            continue
        await execute_webhook_retry(redis, record=record)
        processed += 1
    return processed
