"""Serialized FIFO rate-limited SMS queue worker, recovery sweep, and gateway health inspector."""

import asyncio
import json
import secrets
import time
import uuid
from collections.abc import AsyncIterator, Awaitable
from contextlib import asynccontextmanager, suppress
from datetime import timedelta
from typing import Any, cast
from urllib.parse import urlsplit

import httpx
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_session_factory
from app.core.enums import NotificationChannel, NotificationDeliveryStatus, SMSProviderType
from app.core.logging import get_logger
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.redis import get_redis_client
from app.core.time import to_ist, utc_now
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric

logger = get_logger("app.workers.jobs.sms_queue")

SMS_OTP_QUEUE_KEY = "sms:otp_queue"
SMS_FIFO_QUEUE_KEY = "sms:fifo_queue"
SMS_DRAIN_LOCK_KEY = "sms:drain:lock"
SMS_LAST_SENT_AT_KEY = "sms:last_sent_at"
SMS_PROCESSING_KEY = "sms:processing"
SMS_WAKEUP_CHANNEL = "sms:wakeup"
SMS_WS_ONLINE_KEY = "sms:ws_gateway:online"
SMS_OTP_RESULT_PREFIX = "sms:otp_result:"

_LOCK_TTL_SECONDS = 60
_MAX_SMS_ATTEMPTS = 3


def sms_daily_count_key() -> str:
    """Return Redis daily counter key for today's IST date."""
    return f"sms:daily_count:{to_ist(utc_now()).date().isoformat()}"


@asynccontextmanager
async def _optional_db_session(db: AsyncSession | None) -> AsyncIterator[AsyncSession]:
    if db is not None:
        yield db
        return
    factory = get_session_factory()
    async with factory() as session:
        yield session


async def enqueue_sms_delivery(
    redis: Redis,
    *,
    log_id: str | uuid.UUID,
    phone: str,
    message: str,
    recipient_label: str | None = None,
    priority: bool = False,
    attempt: int = 1,
    result_key: str | None = None,
) -> int:
    """Push a formatted SMS delivery item onto the priority OTP or standard FIFO queue."""
    queue_key = SMS_OTP_QUEUE_KEY if priority else SMS_FIFO_QUEUE_KEY
    payload = json.dumps(
        {
            "log_id": str(log_id),
            "phone": phone,
            "message": message,
            "recipient_label": recipient_label,
            "priority": priority,
            "attempt": int(attempt),
            "result_key": result_key,
            "enqueued_at": utc_now().isoformat(),
        },
        separators=(",", ":"),
    )
    depth = await cast(Awaitable[int], redis.rpush(queue_key, payload))
    with suppress(Exception):
        await redis.publish(SMS_WAKEUP_CHANNEL, "1")
    return int(depth)


async def trigger_sms_drain(settings: Settings | None = None) -> None:
    """Best-effort wake up WS relay or enqueue ARQ `drain_sms_queue_job`."""
    cfg = settings or get_settings()
    if cfg.sms_provider == SMSProviderType.WS_RELAY:
        try:
            r = get_redis_client()
            await r.publish(SMS_WAKEUP_CHANNEL, "1")
        except Exception:
            logger.debug("sms_ws_wakeup_skipped")
        return
    try:
        from arq import create_pool
        from arq.connections import RedisSettings

        pool = await create_pool(RedisSettings.from_dsn(cfg.redis_url))
        try:
            await pool.enqueue_job("drain_sms_queue_job")
        finally:
            await pool.aclose()
    except Exception:
        logger.debug("sms_drain_arq_trigger_skipped")


async def _release_lock(redis: Redis, lock_token: str) -> None:
    current = await redis.get(SMS_DRAIN_LOCK_KEY)
    if current == lock_token:
        await redis.delete(SMS_DRAIN_LOCK_KEY)


async def _pop_next_sms_item(redis: Redis) -> tuple[str, str] | None:
    raw = await cast(Awaitable[str | None], redis.lpop(SMS_OTP_QUEUE_KEY))
    if raw is not None:
        return SMS_OTP_QUEUE_KEY, raw
    raw = await cast(Awaitable[str | None], redis.lpop(SMS_FIFO_QUEUE_KEY))
    if raw is not None:
        return SMS_FIFO_QUEUE_KEY, raw
    return None


async def _respect_rate_limit(redis: Redis, rate_limit_seconds: float) -> None:
    if rate_limit_seconds <= 0:
        return
    last_raw = await redis.get(SMS_LAST_SENT_AT_KEY)
    if last_raw is None:
        return
    try:
        last_ts = float(last_raw)
    except ValueError:
        return
    elapsed = time.time() - last_ts
    remaining = rate_limit_seconds - elapsed
    if remaining > 0:
        await asyncio.sleep(remaining)


async def drain_sms_queue_job(
    ctx: dict[Any, Any],
    *,
    db: AsyncSession | None = None,
    redis: Redis | None = None,
    adapters: AdapterRegistry | None = None,
    settings: Settings | None = None,
) -> dict[str, int]:
    """Drain OTP + FIFO SMS queues one message at a time respecting rate limit and daily cap."""
    _ = ctx
    t0 = time.monotonic()
    target_settings = settings or get_settings()
    target_redis = redis or get_redis_client()
    if target_settings.sms_provider == SMSProviderType.WS_RELAY and adapters is None:
        with suppress(Exception):
            await target_redis.publish(SMS_WAKEUP_CHANNEL, "1")
        return {"sent": 0, "failed": 0, "requeued": 0, "skipped": 0}
    target_adapters = adapters or get_adapters()

    lock_token = secrets.token_hex(12)
    acquired = await target_redis.set(
        SMS_DRAIN_LOCK_KEY,
        lock_token,
        nx=True,
        ex=_LOCK_TTL_SECONDS,
    )
    if not acquired:
        return {"sent": 0, "failed": 0, "requeued": 0, "skipped": 0}

    sent = 0
    failed = 0
    requeued = 0
    skipped = 0
    retried_this_pass: set[str] = set()

    try:
        async with _optional_db_session(db) as target_db:
            while True:
                daily_key = sms_daily_count_key()
                daily_count = int(await target_redis.get(daily_key) or 0)
                if daily_count >= int(target_settings.sms_daily_cap):
                    logger.warning(
                        "sms_daily_cap_reached",
                        daily_count=daily_count,
                        daily_cap=target_settings.sms_daily_cap,
                    )
                    break

                popped = await _pop_next_sms_item(target_redis)
                if popped is None:
                    break
                queue_key, raw_item = popped

                try:
                    item = json.loads(raw_item)
                except json.JSONDecodeError:
                    skipped += 1
                    continue
                if not isinstance(item, dict):
                    skipped += 1
                    continue

                log_id_str = str(item.get("log_id") or "")
                phone = str(item.get("phone") or "").strip()
                message = str(item.get("message") or "")
                priority = bool(item.get("priority", False))
                attempt = int(item.get("attempt", 1))
                retry_key = f"{log_id_str}:{phone}"

                if retry_key in retried_this_pass:
                    # Push back to head and yield so retries don't spin tightly in one drain pass.
                    await cast(Awaitable[int], target_redis.lpush(queue_key, raw_item))
                    break

                await target_redis.set(
                    SMS_PROCESSING_KEY,
                    json.dumps(
                        {
                            "log_id": log_id_str,
                            "phone": phone,
                            "attempt": attempt,
                            "started_at": utc_now().isoformat(),
                        }
                    ),
                    ex=30,
                )

                log_row: NotificationLog | None = None
                try:
                    log_uuid = uuid.UUID(log_id_str)
                    log_row = (
                        await target_db.execute(
                            select(NotificationLog).where(NotificationLog.id == log_uuid)
                        )
                    ).scalar_one_or_none()
                except ValueError:
                    log_row = None

                if log_row is not None and log_row.status in {
                    NotificationDeliveryStatus.SENT.value,
                    NotificationDeliveryStatus.DELIVERED.value,
                    NotificationDeliveryStatus.SKIPPED.value,
                }:
                    skipped += 1
                    continue

                if not phone:
                    if log_row is not None:
                        log_row.status = NotificationDeliveryStatus.SKIPPED.value
                        log_row.error_message = "Recipient has no phone number."
                        await target_db.commit()
                    skipped += 1
                    continue

                dlt_template_id: str | None = None
                if log_row is not None:
                    dlt_template_id = (
                        await target_db.execute(
                            select(NotificationTemplate.dlt_template_id).where(
                                NotificationTemplate.event == log_row.event,
                                NotificationTemplate.channel == NotificationChannel.SMS.value,
                            )
                        )
                    ).scalar_one_or_none()

                await _respect_rate_limit(target_redis, float(target_settings.sms_rate_limit_seconds))

                max_chars = max(20, int(target_settings.sms_max_chars or 160))
                bounded_message = message[:max_chars]

                try:
                    sms_res = await target_adapters.sms.send_sms(
                        phone,
                        bounded_message,
                        dlt_template_id=dlt_template_id,
                    )
                    await target_redis.set(SMS_LAST_SENT_AT_KEY, str(time.time()), ex=3600)
                    await target_redis.incr(daily_key)
                    await target_redis.expire(daily_key, 172_800)

                    if log_row is not None:
                        log_row.status = NotificationDeliveryStatus.SENT.value
                        log_row.provider_message_id = sms_res.message_id
                        log_row.sent_at = utc_now()
                        log_row.error_message = None
                        await target_db.commit()
                    sent += 1
                except Exception as exc:
                    err_text = str(exc)[:500]
                    logger.warning(
                        "sms_queue_send_failed",
                        log_id=log_id_str,
                        attempt=attempt,
                        error=err_text,
                    )
                    if attempt < _MAX_SMS_ATTEMPTS:
                        retried_this_pass.add(retry_key)
                        await enqueue_sms_delivery(
                            target_redis,
                            log_id=log_id_str,
                            phone=phone,
                            message=bounded_message,
                            recipient_label=item.get("recipient_label"),
                            priority=priority,
                            attempt=attempt + 1,
                        )
                        if log_row is not None:
                            log_row.error_message = f"Attempt {attempt} failed: {err_text}"
                            await target_db.commit()
                        requeued += 1
                    else:
                        if log_row is not None:
                            log_row.status = NotificationDeliveryStatus.FAILED.value
                            log_row.error_message = err_text
                            await target_db.commit()
                        await push_dead_letter(
                            target_redis,
                            job_id=log_id_str or phone,
                            job_name="drain_sms_queue_job",
                            error=err_text,
                            attempts=attempt,
                            payload={"phone": phone, "priority": priority},
                        )
                        failed += 1
    finally:
        await target_redis.delete(SMS_PROCESSING_KEY)
        await _release_lock(target_redis, lock_token)

    with suppress(Exception):
        await record_job_metric(
            target_redis,
            "drain_sms_queue_job",
            succeeded=(failed == 0),
            duration_ms=elapsed_ms(t0),
        )

    return {"sent": sent, "failed": failed, "requeued": requeued, "skipped": skipped}


async def _queued_sms_log_ids(redis: Redis) -> set[str]:
    ids: set[str] = set()
    for q_key in (SMS_OTP_QUEUE_KEY, SMS_FIFO_QUEUE_KEY):
        items = await cast(Awaitable[list[str]], redis.lrange(q_key, 0, -1))
        for raw in items:
            try:
                parsed = json.loads(raw)
                if isinstance(parsed, dict) and parsed.get("log_id"):
                    ids.add(str(parsed["log_id"]))
            except Exception:
                continue
    proc_raw = await redis.get(SMS_PROCESSING_KEY)
    if proc_raw:
        try:
            proc = json.loads(proc_raw)
            if isinstance(proc, dict) and proc.get("log_id"):
                ids.add(str(proc["log_id"]))
        except Exception:
            pass
    return ids


async def sweep_queued_sms_job(
    ctx: dict[Any, Any],
    *,
    db: AsyncSession | None = None,
    redis: Redis | None = None,
    settings: Settings | None = None,
) -> int:
    """Recover stale queued SMS NotificationLog rows older than 60s back into sms:fifo_queue."""
    _ = ctx
    t0 = time.monotonic()
    target_settings = settings or get_settings()
    target_redis = redis or get_redis_client()
    cutoff = utc_now() - timedelta(seconds=60)
    recovered = 0

    async with _optional_db_session(db) as target_db:
        rows = list(
            (
                await target_db.execute(
                    select(NotificationLog)
                    .where(
                        NotificationLog.channel == NotificationChannel.SMS.value,
                        NotificationLog.status == NotificationDeliveryStatus.QUEUED.value,
                        NotificationLog.created_at <= cutoff,
                    )
                    .order_by(NotificationLog.created_at.asc())
                    .limit(100)
                )
            )
            .scalars()
            .all()
        )
        already_queued = await _queued_sms_log_ids(target_redis)
        for row in rows:
            if row.provider_message_id and row.provider_message_id.startswith("undo:"):
                continue
            if str(row.id) in already_queued:
                continue
            if not row.recipient:
                row.status = NotificationDeliveryStatus.SKIPPED.value
                row.error_message = "Recipient has no phone number."
                continue
            await enqueue_sms_delivery(
                target_redis,
                log_id=row.id,
                phone=row.recipient,
                message=row.body[: max(20, int(target_settings.sms_max_chars or 160))],
                recipient_label=row.subject,
                priority=False,
                attempt=1,
            )
            recovered += 1
        await target_db.commit()

    if recovered > 0:
        await trigger_sms_drain(target_settings)

    with suppress(Exception):
        await record_job_metric(
            target_redis,
            "sweep_queued_sms_job",
            succeeded=True,
            duration_ms=elapsed_ms(t0),
        )
    return recovered


async def _probe_gateway_health(settings: Settings, redis: Redis | None = None) -> tuple[bool, str]:
    provider = settings.sms_provider
    if provider == SMSProviderType.CONSOLE:
        return True, "console_dev"
    if provider == SMSProviderType.WS_RELAY:
        if not settings.sms_provider_api_key.strip():
            return False, "unconfigured"
        if redis is not None and await redis.get(SMS_WS_ONLINE_KEY):
            return True, "ws_connected"
        return False, "ws_disconnected"
    if provider in {SMSProviderType.MSG91, SMSProviderType.TWILIO}:
        configured = bool(settings.sms_provider_api_key.strip())
        return configured, "configured" if configured else "unconfigured"

    webhook_url = settings.sms_webhook_url.strip()
    if not webhook_url:
        return False, "unconfigured"

    parsed = urlsplit(webhook_url)
    if not parsed.scheme or not parsed.netloc:
        return False, "invalid_url"
    health_url = f"{parsed.scheme}://{parsed.netloc}/healthz"
    headers = {"x-api-key": settings.sms_provider_api_key} if settings.sms_provider_api_key else {}
    try:
        async with httpx.AsyncClient(timeout=2.0) as client:
            resp = await client.get(health_url, headers=headers)
        if 200 <= resp.status_code < 300:
            return True, "healthy"
        return False, f"http_{resp.status_code}"
    except Exception as exc:
        return False, f"unreachable:{type(exc).__name__}"


async def get_sms_queue_status(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    limit: int = 30,
) -> dict[str, Any]:
    """Inspect live SMS queue depth, daily usage, gateway health, and recent SMS log entries."""
    provider = settings.sms_provider.value
    if settings.sms_provider == SMSProviderType.CONSOLE:
        gateway_configured = False
    elif settings.sms_provider in {SMSProviderType.WEBHOOK, SMSProviderType.TERMUX}:
        gateway_configured = bool(settings.sms_webhook_url.strip())
    else:
        gateway_configured = bool(settings.sms_provider_api_key.strip())

    gateway_healthy, gateway_status = await _probe_gateway_health(settings, redis)
    otp_depth = int(await cast(Awaitable[int], redis.llen(SMS_OTP_QUEUE_KEY)))
    fifo_depth = int(await cast(Awaitable[int], redis.llen(SMS_FIFO_QUEUE_KEY)))
    daily_sent_count = int(await redis.get(sms_daily_count_key()) or 0)

    rows = list(
        (
            await db.execute(
                select(NotificationLog)
                .where(NotificationLog.channel == NotificationChannel.SMS.value)
                .order_by(NotificationLog.created_at.desc(), NotificationLog.id.desc())
                .limit(max(1, min(limit, 200)))
            )
        )
        .scalars()
        .all()
    )
    recent_items = [
        {
            "id": str(r.id),
            "user_id": str(r.user_id) if r.user_id else None,
            "booking_id": str(r.booking_id) if r.booking_id else None,
            "event": r.event,
            "recipient": r.recipient,
            "subject": r.subject,
            "body": r.body,
            "status": r.status,
            "provider_message_id": r.provider_message_id,
            "error_message": r.error_message,
            "sent_at": r.sent_at.isoformat() if r.sent_at else None,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]

    return {
        "provider": provider,
        "gateway_configured": gateway_configured,
        "gateway_healthy": gateway_healthy,
        "gateway_status": gateway_status,
        "rate_limit_seconds": float(settings.sms_rate_limit_seconds),
        "daily_sent_count": daily_sent_count,
        "daily_cap": int(settings.sms_daily_cap),
        "pending_queue_depth": otp_depth + fifo_depth,
        "recent_items": recent_items,
    }
