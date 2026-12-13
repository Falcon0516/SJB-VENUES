"""Outbound WebSocket SMS relay endpoint for connecting Android Termux gateway over HTTPS/WSS."""

from __future__ import annotations

import asyncio
import hmac
import json
import secrets
import time
import uuid
from collections.abc import Awaitable, Callable
from contextlib import AbstractAsyncContextManager, suppress
from typing import Any, cast

from fastapi import WebSocket, WebSocketDisconnect
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.database import get_session_factory
from app.core.enums import NotificationChannel, NotificationDeliveryStatus
from app.core.logging import get_logger
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.time import utc_now
from app.workers.jobs.metrics import push_dead_letter
from app.workers.jobs.sms_queue import (
    SMS_DRAIN_LOCK_KEY,
    SMS_FIFO_QUEUE_KEY,
    SMS_LAST_SENT_AT_KEY,
    SMS_OTP_QUEUE_KEY,
    SMS_PROCESSING_KEY,
    SMS_WAKEUP_CHANNEL,
    SMS_WS_ONLINE_KEY,
    enqueue_sms_delivery,
    sms_daily_count_key,
)

logger = get_logger("app.modules.notifications.sms_gateway_ws")

_WS_ONLINE_TTL_SECONDS = 45
_WS_SEND_TIMEOUT_SECONDS = 25.0
_MAX_SMS_ATTEMPTS = 3


async def is_ws_gateway_online(redis: Redis) -> tuple[bool, dict[str, Any] | None]:
    """Return True and metadata if an authenticated Termux WebSocket client is alive."""
    raw = await redis.get(SMS_WS_ONLINE_KEY)
    if not raw:
        return False, None
    try:
        parsed = json.loads(raw)
        if isinstance(parsed, dict):
            return True, parsed
    except Exception:
        pass
    return True, {}


async def _set_ws_online(redis: Redis, meta: dict[str, Any]) -> None:
    await redis.set(
        SMS_WS_ONLINE_KEY,
        json.dumps(meta, separators=(",", ":")),
        ex=_WS_ONLINE_TTL_SECONDS,
    )


async def _pop_next_item(redis: Redis) -> tuple[str, str] | None:
    raw = await cast(Awaitable[str | None], redis.lpop(SMS_OTP_QUEUE_KEY))
    if raw is not None:
        return SMS_OTP_QUEUE_KEY, raw
    raw = await cast(Awaitable[str | None], redis.lpop(SMS_FIFO_QUEUE_KEY))
    if raw is not None:
        return SMS_FIFO_QUEUE_KEY, raw
    return None


async def _wait_rate_limit(redis: Redis, rate_limit_seconds: float) -> None:
    if rate_limit_seconds <= 0:
        return
    last_raw = await redis.get(SMS_LAST_SENT_AT_KEY)
    if last_raw is None:
        return
    try:
        last_ts = float(last_raw)
    except ValueError:
        return
    remaining = rate_limit_seconds - (time.time() - last_ts)
    if remaining > 0:
        await asyncio.sleep(remaining)


async def _publish_result_key(
    redis: Redis,
    result_key: str | None,
    *,
    ok: bool,
    message_id: str | None = None,
    error: str | None = None,
) -> None:
    if not result_key:
        return
    payload = json.dumps(
        {"ok": ok, "message_id": message_id, "error": error},
        separators=(",", ":"),
    )
    await cast(Awaitable[int], redis.rpush(result_key, payload))
    await redis.expire(result_key, 30)


async def _release_drain_lock(redis: Redis, lock_token: str) -> None:
    current = await redis.get(SMS_DRAIN_LOCK_KEY)
    if current == lock_token:
        await redis.delete(SMS_DRAIN_LOCK_KEY)


async def handle_sms_gateway_ws(
    websocket: WebSocket,
    *,
    redis: Redis,
    settings: Settings,
    session_factory: Callable[[], AbstractAsyncContextManager[AsyncSession]] | None = None,
) -> None:
    """Handle an authenticated outbound WebSocket connection from the Android Termux SMS relay."""
    expected_key = settings.sms_provider_api_key.strip()
    provided_key = (
        websocket.headers.get("x-api-key")
        or websocket.query_params.get("key")
        or ""
    ).strip()
    if not expected_key or not provided_key or not hmac.compare_digest(
        provided_key.encode("utf-8"),
        expected_key.encode("utf-8"),
    ):
        await websocket.close(code=1008, reason="Unauthorized")
        return

    await websocket.accept()
    db_factory = session_factory or get_session_factory()
    conn_meta: dict[str, Any] = {
        "connected_at": utc_now().isoformat(),
        "last_seen": utc_now().isoformat(),
        "device": websocket.query_params.get("device", "termux-android"),
        "transport": "websocket",
    }
    await _set_ws_online(redis, conn_meta)
    await websocket.send_json(
        {
            "type": "welcome",
            "max_chars": int(settings.sms_max_chars or 160),
            "rate_limit_seconds": float(settings.sms_rate_limit_seconds),
        }
    )

    pending: dict[str, asyncio.Future[dict[str, Any]]] = {}
    stop_event = asyncio.Event()
    wakeup_event = asyncio.Event()
    wakeup_event.set()
    loop = asyncio.get_running_loop()

    async def _reader() -> None:
        try:
            while not stop_event.is_set():
                data = await websocket.receive_json()
                if not isinstance(data, dict):
                    continue
                msg_type = str(data.get("type") or "").strip().lower()
                if msg_type in {"heartbeat", "ping"}:
                    conn_meta["last_seen"] = utc_now().isoformat()
                    if "termux_sms_send_available" in data:
                        conn_meta["termux_sms_send_available"] = bool(
                            data["termux_sms_send_available"]
                        )
                    await _set_ws_online(redis, conn_meta)
                    await websocket.send_json({"type": "pong", "ts": utc_now().isoformat()})
                elif msg_type == "sms_result":
                    job_id = str(data.get("job_id") or "")
                    fut = pending.pop(job_id, None)
                    if fut is not None and not fut.done():
                        fut.set_result(data)
        except WebSocketDisconnect:
            pass
        except Exception as exc:
            logger.warning("ws_sms_reader_stopped", error=str(exc))
        finally:
            stop_event.set()
            wakeup_event.set()
            for fut in pending.values():
                if not fut.done():
                    fut.set_exception(ConnectionError("SMS gateway WebSocket disconnected"))
            pending.clear()

    async def _pubsub_listener() -> None:
        pubsub = redis.pubsub()
        try:
            await pubsub.subscribe(SMS_WAKEUP_CHANNEL)
            while not stop_event.is_set():
                msg = await pubsub.get_message(ignore_subscribe_messages=True, timeout=1.0)
                if msg is not None:
                    wakeup_event.set()
        except Exception:
            pass
        finally:
            with suppress(Exception):
                await pubsub.unsubscribe(SMS_WAKEUP_CHANNEL)
                await pubsub.aclose()  # type: ignore[no-untyped-call]

    async def _dispatcher() -> None:
        while not stop_event.is_set():
            with suppress(TimeoutError):
                await asyncio.wait_for(wakeup_event.wait(), timeout=1.5)
            wakeup_event.clear()
            if stop_event.is_set():
                break

            lock_token = secrets.token_hex(12)
            acquired = await redis.set(
                SMS_DRAIN_LOCK_KEY,
                lock_token,
                nx=True,
                ex=60,
            )
            if not acquired:
                continue

            try:
                while not stop_event.is_set():
                    daily_key = sms_daily_count_key()
                    daily_count = int(await redis.get(daily_key) or 0)
                    if daily_count >= int(settings.sms_daily_cap):
                        break

                    popped = await _pop_next_item(redis)
                    if popped is None:
                        break
                    queue_key, raw_item = popped

                    try:
                        item = json.loads(raw_item)
                    except json.JSONDecodeError:
                        continue
                    if not isinstance(item, dict):
                        continue

                    log_id_str = str(item.get("log_id") or "")
                    phone = str(item.get("phone") or "").strip()
                    message = str(item.get("message") or "")
                    priority = bool(item.get("priority", False))
                    attempt = int(item.get("attempt", 1))
                    result_key = (
                        str(item["result_key"]) if item.get("result_key") else None
                    )
                    max_chars = max(20, int(settings.sms_max_chars or 160))
                    bounded_message = message[:max_chars]

                    if not priority:
                        await _wait_rate_limit(redis, float(settings.sms_rate_limit_seconds))

                    if stop_event.is_set():
                        await cast(Awaitable[int], redis.lpush(queue_key, raw_item))
                        break

                    if not phone:
                        await _publish_result_key(
                            redis, result_key, ok=False, error="Missing recipient phone number."
                        )
                        continue

                    async with db_factory() as db:
                        log_row: NotificationLog | None = None
                        try:
                            log_uuid = uuid.UUID(log_id_str)
                            log_row = (
                                await db.execute(
                                    select(NotificationLog).where(
                                        NotificationLog.id == log_uuid
                                    )
                                )
                            ).scalar_one_or_none()
                        except ValueError:
                            log_row = None

                        if log_row is not None and log_row.status in {
                            NotificationDeliveryStatus.SENT.value,
                            NotificationDeliveryStatus.DELIVERED.value,
                            NotificationDeliveryStatus.SKIPPED.value,
                        }:
                            await _publish_result_key(
                                redis,
                                result_key,
                                ok=True,
                                message_id=log_row.provider_message_id,
                            )
                            continue

                        job_id = secrets.token_hex(10)
                        fut: asyncio.Future[dict[str, Any]] = loop.create_future()
                        pending[job_id] = fut

                        await redis.set(
                            SMS_PROCESSING_KEY,
                            json.dumps(
                                {
                                    "log_id": log_id_str,
                                    "phone": phone,
                                    "attempt": attempt,
                                    "transport": "websocket",
                                }
                            ),
                            ex=30,
                        )
                        await websocket.send_json(
                            {
                                "type": "send_sms",
                                "job_id": job_id,
                                "phone": phone,
                                "message": bounded_message,
                                "sim_slot": int(settings.sms_webhook_sim_slot),
                                "priority": priority,
                            }
                        )

                        try:
                            res_data = await asyncio.wait_for(
                                fut, timeout=_WS_SEND_TIMEOUT_SECONDS
                            )
                        except (ConnectionError, TimeoutError) as exc:
                            pending.pop(job_id, None)
                            if priority and attempt >= 2:
                                await _publish_result_key(
                                    redis, result_key, ok=False, error=str(exc)
                                )
                            else:
                                await cast(Awaitable[int], redis.lpush(queue_key, raw_item))
                            logger.warning(
                                "ws_sms_send_interrupted",
                                log_id=log_id_str,
                                error=str(exc),
                            )
                            break

                        if res_data.get("ok"):
                            msg_id = str(
                                res_data.get("message_id")
                                or f"ws_{secrets.token_hex(6)}"
                            )
                            await redis.set(
                                SMS_LAST_SENT_AT_KEY, str(time.time()), ex=3600
                            )
                            await redis.incr(daily_key)
                            await redis.expire(daily_key, 172_800)
                            if log_row is not None:
                                log_row.status = NotificationDeliveryStatus.SENT.value
                                log_row.provider_message_id = msg_id
                                log_row.sent_at = utc_now()
                                log_row.error_message = None
                                await db.commit()
                            await _publish_result_key(
                                redis, result_key, ok=True, message_id=msg_id
                            )
                        else:
                            err_text = str(res_data.get("error") or "Termux relay failed.")[:500]
                            if priority or attempt >= _MAX_SMS_ATTEMPTS:
                                if log_row is not None:
                                    log_row.status = NotificationDeliveryStatus.FAILED.value
                                    log_row.error_message = err_text
                                    await db.commit()
                                await push_dead_letter(
                                    redis,
                                    job_id=log_id_str or phone,
                                    job_name="ws_sms_relay",
                                    error=err_text,
                                    attempts=attempt,
                                    payload={"phone": phone, "priority": priority},
                                )
                                await _publish_result_key(
                                    redis, result_key, ok=False, error=err_text
                                )
                            else:
                                await enqueue_sms_delivery(
                                    redis,
                                    log_id=log_id_str,
                                    phone=phone,
                                    message=bounded_message,
                                    recipient_label=item.get("recipient_label"),
                                    priority=priority,
                                    attempt=attempt + 1,
                                    result_key=result_key,
                                )
                                if log_row is not None:
                                    log_row.error_message = f"Attempt {attempt}: {err_text}"
                                    await db.commit()
            finally:
                with suppress(Exception):
                    await redis.delete(SMS_PROCESSING_KEY)
                    await _release_drain_lock(redis, lock_token)

    try:
        await asyncio.gather(_reader(), _pubsub_listener(), _dispatcher())
    finally:
        stop_event.set()
        with suppress(Exception):
            await redis.delete(SMS_WS_ONLINE_KEY)


# Unused import safeguard for NotificationTemplate lookup compatibility
_ = NotificationChannel, NotificationTemplate
