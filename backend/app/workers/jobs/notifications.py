"""Notification delivery worker jobs with exponential backoff retry and dead-letter handling."""

import time
import uuid
from typing import Any

from arq import Retry
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.database import get_session_factory
from app.core.enums import NotificationChannel, NotificationDeliveryStatus
from app.core.logging import get_logger
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.redis import get_redis_client
from app.core.time import utc_now
from app.modules.notifications import service as notification_service
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric

logger = get_logger("app.workers.jobs.notifications")


def compute_backoff_seconds(attempt: int) -> int:
    return int(min(1800, (2 ** max(1, attempt)) * 10))


async def execute_notification_dispatch(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    notification_log_id: str,
    attempt: int = 1,
    max_attempts: int = 4,
) -> str:
    t0 = time.monotonic()
    try:
        log_uuid = uuid.UUID(notification_log_id)
    except ValueError:
        return "invalid_id"

    log_row = (
        await db.execute(select(NotificationLog).where(NotificationLog.id == log_uuid))
    ).scalar_one_or_none()
    if log_row is None:
        return "not_found"

    if log_row.status in {
        NotificationDeliveryStatus.SENT.value,
        NotificationDeliveryStatus.DELIVERED.value,
        NotificationDeliveryStatus.SKIPPED.value,
    }:
        return log_row.status

    try:
        if log_row.channel == NotificationChannel.EMAIL.value:
            subj = log_row.subject or "SJB Venue Hub Notification"
            html = notification_service.render_branded_email_html(
                subject=subj,
                body_text=log_row.body,
            )
            res = await adapters.email.send_email(
                to=log_row.recipient,
                subject=subj,
                body_text=log_row.body,
                body_html=html,
            )
            log_row.provider_message_id = res.message_id
            log_row.status = NotificationDeliveryStatus.SENT.value
        elif log_row.channel == NotificationChannel.SMS.value:
            tpl = (
                await db.execute(
                    select(NotificationTemplate.dlt_template_id).where(
                        NotificationTemplate.event == log_row.event,
                        NotificationTemplate.channel == NotificationChannel.SMS.value,
                    )
                )
            ).scalar_one_or_none()
            sms_res = await adapters.sms.send_sms(
                log_row.recipient,
                log_row.body,
                dlt_template_id=tpl,
            )
            log_row.provider_message_id = sms_res.message_id
            log_row.status = NotificationDeliveryStatus.SENT.value
        elif log_row.channel == NotificationChannel.PUSH.value:
            push_res = await adapters.push.send_push(
                token=log_row.recipient,
                title=log_row.subject or "SJB Venue Hub",
                body=log_row.body,
                data={
                    "event": log_row.event,
                    "booking_id": str(log_row.booking_id) if log_row.booking_id else "",
                },
            )
            log_row.provider_message_id = push_res.message_id
            log_row.status = NotificationDeliveryStatus.SENT.value
        else:
            log_row.status = NotificationDeliveryStatus.DELIVERED.value

        log_row.error_message = None
        log_row.sent_at = utc_now()
        await db.commit()
        await record_job_metric(
            redis, "dispatch_notification_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return log_row.status
    except Exception as exc:
        log_row.error_message = str(exc)
        if attempt >= max_attempts:
            log_row.status = NotificationDeliveryStatus.FAILED.value
            await db.commit()
            await record_job_metric(
                redis, "dispatch_notification_job", succeeded=False, duration_ms=elapsed_ms(t0)
            )
            await push_dead_letter(
                redis,
                job_id=notification_log_id,
                job_name="dispatch_notification_job",
                error=str(exc),
                attempts=attempt,
                payload={"channel": log_row.channel, "event": log_row.event},
            )
            return NotificationDeliveryStatus.FAILED.value

        await db.commit()
        raise Retry(defer=compute_backoff_seconds(attempt)) from exc


async def dispatch_notification_job(
    ctx: dict[Any, Any],
    notification_log_id: str,
    attempt: int | None = None,
    max_attempts: int = 4,
) -> str:
    job_try = int(attempt if attempt is not None else ctx.get("job_try", 1))
    redis = get_redis_client()
    adapters = get_adapters()
    factory = get_session_factory()
    async with factory() as db:
        return await execute_notification_dispatch(
            db,
            redis,
            adapters,
            notification_log_id=notification_log_id,
            attempt=job_try,
            max_attempts=max_attempts,
        )


async def execute_sweep_pending_notifications(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
) -> int:
    """Sweep non-SMS queued NotificationLog rows, skipping undo-pending and undo-cancelled rows."""
    t0 = time.monotonic()
    dispatched = 0
    rows = list(
        (
            await db.execute(
                select(NotificationLog)
                .where(
                    NotificationLog.status == NotificationDeliveryStatus.QUEUED.value,
                    NotificationLog.channel != NotificationChannel.SMS.value,
                )
                .order_by(NotificationLog.created_at.asc())
                .limit(50)
            )
        )
        .scalars()
        .all()
    )
    for row in rows:
        if row.provider_message_id and row.provider_message_id.startswith("undo:"):
            cancel_token_id = row.provider_message_id.split("undo:", 1)[1]
            if await redis.get(f"notif:cancelled:{cancel_token_id}"):
                row.status = NotificationDeliveryStatus.SKIPPED.value
                row.error_message = "Cancelled during undo grace window."
                await db.commit()
                continue
            if await redis.get(f"notif:pending:{cancel_token_id}"):
                continue
        try:
            await execute_notification_dispatch(
                db,
                redis,
                adapters,
                notification_log_id=str(row.id),
                attempt=1,
                max_attempts=1,
            )
            dispatched += 1
        except Exception:
            continue
    await record_job_metric(
        redis, "sweep_pending_notifications_job", succeeded=True, duration_ms=elapsed_ms(t0)
    )
    return dispatched


async def sweep_pending_notifications_job(
    ctx: dict[Any, Any],
    *,
    db: AsyncSession | None = None,
    redis: Redis | None = None,
    adapters: AdapterRegistry | None = None,
) -> int:
    _ = ctx
    target_redis = redis or get_redis_client()
    target_adapters = adapters or get_adapters()
    if db is not None:
        return await execute_sweep_pending_notifications(db, target_redis, target_adapters)
    factory = get_session_factory()
    async with factory() as session:
        return await execute_sweep_pending_notifications(session, target_redis, target_adapters)


async def dispatch_event_notifications_job(
    ctx: dict[Any, Any],
    event: str,
    user_id: str | None = None,
    booking_id: str | None = None,
    context: dict[str, Any] | None = None,
) -> int:
    """Fan out a domain notification event across enabled channels in the worker."""
    _ = ctx
    t0 = time.monotonic()
    redis = get_redis_client()
    adapters = get_adapters()
    factory = get_session_factory()
    async with factory() as db:
        logs = await notification_service.dispatch_event(
            db,
            redis,
            adapters,
            event=event,
            user_id=uuid.UUID(user_id) if user_id else None,
            booking_id=uuid.UUID(booking_id) if booking_id else None,
            context=context,
        )
        await db.commit()
    await record_job_metric(
        redis, "dispatch_event_notifications_job", succeeded=True, duration_ms=elapsed_ms(t0)
    )
    return len(logs)
