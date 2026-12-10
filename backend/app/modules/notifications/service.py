"""Notification service: template engine, email artwork, quiet hours, and dispatch pipeline."""

import base64
import re
import uuid
from datetime import datetime
from functools import lru_cache
from pathlib import Path
from typing import Any, Literal, cast

from fastapi import status
from jinja2 import Environment, FileSystemLoader, TemplateSyntaxError, select_autoescape
from jinja2.sandbox import SandboxedEnvironment
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.enums import (
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
)
from app.core.errors import AppError
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.time import to_ist, utc_now
from app.modules.audit import service as audit_service
from app.modules.notifications import repository
from app.modules.notifications.defaults import (
    NOTIFICATION_VARIABLES_CATALOGUE,
    STAFF_NOTIFICATION_EVENTS,
    URGENT_NOTIFICATION_EVENTS,
)
from app.modules.notifications.schemas import (
    DeviceRead,
    DeviceRegisterRequest,
    NotificationLogRead,
    NotificationPreferencesPayload,
    NotificationTemplateListResponse,
    NotificationTemplatePreviewRequest,
    NotificationTemplatePreviewResponse,
    NotificationTemplateRead,
    NotificationTemplateTestSendRequest,
    NotificationTemplateUpdateRequest,
    NotificationTestSendResponse,
    NotificationVariableRead,
)
from app.modules.settings import service as settings_service

logger = get_logger("app.modules.notifications")

TEMPLATES_DIR = Path(__file__).resolve().parents[2] / "templates"
EMAIL_ASSETS_DIR = TEMPLATES_DIR / "email" / "assets"

UNSAFE_TEMPLATE_RE = re.compile(
    r"<\s*(script|iframe|object|embed)\b|javascript:|on[a-z]+\s*=|\{%\s*(import|include|extends)\b",
    re.IGNORECASE,
)


@lru_cache(maxsize=4)
def _email_asset_data_uri(filename: str) -> str:
    path = EMAIL_ASSETS_DIR / filename
    raw = path.read_bytes()
    b64 = base64.b64encode(raw).decode("ascii")
    return f"data:image/webp;base64,{b64}"


def _sample_variables() -> dict[str, str]:
    return {
        "renter_name": "Ananya Rao",
        "venue": "Main Auditorium",
        "date": "12 Dec 2026, 09:00 AM – 03:00 PM IST",
        "amount": "₹48,808",
        "deadline": "11 Dec 2026, 06:00 PM IST",
        "booking_ref": "VH-2026-0042",
        "pay_link": "http://localhost:8000/api/v1/dev/mock-checkout/order_sample",
        "reason": "Schedule confirmed with stage setup team",
        "invoice_number": "SJB/2026-27/00001",
        "invoice_url": "http://localhost:8000/api/v1/bookings/sample/invoice",
        "refund_amount": "₹5,000",
        "deposit_amount": "₹5,000",
        "deductions_summary": "",
        "conditions": "No external sound amplification after 08:00 PM IST.",
        "callback_slot": "11:30 AM IST",
        "meeting_link": "https://meet.sjbit.local/venue-desk-0042",
        "hours_waiting": "36",
        "action_url": "http://localhost:8080/bookings/sample",
    }


def validate_template_syntax(template_str: str) -> None:
    if UNSAFE_TEMPLATE_RE.search(template_str):
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            "Notification template contains disallowed HTML or Jinja directives.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    env = SandboxedEnvironment(autoescape=False)
    try:
        env.parse(template_str)
    except TemplateSyntaxError as exc:
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            f"Invalid Jinja2 syntax in template: {exc.message}",
            details={"line": exc.lineno},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc


def render_template_text(template_str: str, context: dict[str, Any]) -> str:
    env = SandboxedEnvironment(autoescape=False)
    try:
        tpl = env.from_string(template_str)
        return tpl.render(**context).strip()
    except Exception as exc:
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            f"Failed to render notification template: {exc}",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc


def render_branded_email_html(
    *,
    subject: str,
    body_text: str,
    cta_url: str | None = None,
    cta_label: str | None = None,
    contact_email: str = "venues@sjbit.edu.in",
    contact_phone: str = "+91-80-28612445",
) -> str:
    env = Environment(
        loader=FileSystemLoader(str(TEMPLATES_DIR)),
        autoescape=select_autoescape(enabled_extensions=("html", "j2", "xml"), default=True),
    )
    tpl = env.get_template("email/base.html.j2")
    paragraphs = [p.strip() for p in body_text.split("\n\n") if p.strip()]
    if not paragraphs:
        paragraphs = [body_text]
    return tpl.render(
        subject=subject,
        paragraphs=paragraphs,
        cta_url=cta_url,
        cta_label=cta_label,
        contact_email=contact_email,
        contact_phone=contact_phone,
        header_image_src=_email_asset_data_uri("header_navy.webp"),
        footer_image_src=_email_asset_data_uri("footer_ivory.webp"),
    )


def _template_to_read(row: NotificationTemplate) -> NotificationTemplateRead:
    return NotificationTemplateRead(
        id=row.id,
        event=row.event,
        channel=row.channel,
        locale=row.locale,
        subject=row.subject,
        body_template=row.body_template,
        variables=list(row.variables or []),
        dlt_template_id=row.dlt_template_id,
        is_active=row.is_active,
        status="published" if row.is_active else "draft",
        updated_by=row.updated_by,
        created_at=row.created_at,
        updated_at=row.updated_at,
    )


def parse_preferences(extra: dict[str, Any] | None) -> NotificationPreferencesPayload:
    raw = (extra or {}).get("notification_preferences")
    if isinstance(raw, dict):
        try:
            return NotificationPreferencesPayload.model_validate(raw)
        except Exception:
            pass
    return NotificationPreferencesPayload()


def is_within_quiet_hours(now_utc: datetime, prefs: NotificationPreferencesPayload) -> bool:
    if not prefs.quiet_hours_enabled:
        return False
    ist_hour = to_ist(now_utc).hour
    start = prefs.quiet_start_hour
    end = prefs.quiet_end_hour
    if start == end:
        return False
    if start > end:
        return ist_hour >= start or ist_hour < end
    return start <= ist_hour < end


async def _resolve_channel_matrix(
    db: AsyncSession, redis: Redis, event_val: str
) -> dict[str, bool]:
    try:
        matrix = await settings_service.get_setting_value(
            db, redis, "notifications.channels_per_event"
        )
        if isinstance(matrix, dict) and isinstance(matrix.get(event_val), dict):
            return {str(k): bool(v) for k, v in matrix[event_val].items()}
    except Exception:
        logger.warning("notification_channel_settings_fallback", notification_event=event_val)
    return {
        "email": True,
        "push": True,
        "in_app": True,
        "sms": event_val
        in {
            NotificationEvent.APPROVED_PAY_NOW.value,
            NotificationEvent.PAYMENT_RECEIVED.value,
            NotificationEvent.PAYMENT_FAILED.value,
            NotificationEvent.HOLD_EXPIRING.value,
            NotificationEvent.REMINDER_24H.value,
            NotificationEvent.REMINDER_2H.value,
        },
    }


async def deliver_log_entry(
    db: AsyncSession,
    adapters: AdapterRegistry,
    log_row: NotificationLog,
    *,
    dlt_template_id: str | None = None,
    device_tokens: list[str] | None = None,
    cta_url: str | None = None,
    cta_label: str | None = None,
    attachments: list[tuple[str, bytes, str]] | None = None,
    push_data: dict[str, str] | None = None,
) -> NotificationLog:
    """Execute delivery for a queued NotificationLog row using configured adapters."""
    now = utc_now()
    ch = log_row.channel

    try:
        if ch == NotificationChannel.IN_APP.value:
            log_row.status = NotificationDeliveryStatus.DELIVERED.value
            log_row.provider_message_id = f"in_app_{log_row.id.hex[:12]}"
            log_row.sent_at = now
            await db.flush()
            return log_row

        if ch == NotificationChannel.EMAIL.value:
            if not log_row.recipient or "@" not in log_row.recipient:
                log_row.status = NotificationDeliveryStatus.SKIPPED.value
                log_row.error_message = "Recipient has no email address."
                await db.flush()
                return log_row
            subj = log_row.subject or "SJB Venue Hub Notification"
            html = render_branded_email_html(
                subject=subj,
                body_text=log_row.body,
                cta_url=cta_url,
                cta_label=cta_label,
            )
            email_res = await adapters.email.send_email(
                to=log_row.recipient,
                subject=subj,
                body_text=log_row.body,
                body_html=html,
                attachments=attachments,
            )
            log_row.status = NotificationDeliveryStatus.SENT.value
            log_row.provider_message_id = email_res.message_id
            log_row.sent_at = now
            await db.flush()
            return log_row

        if ch == NotificationChannel.SMS.value:
            if not log_row.recipient:
                log_row.status = NotificationDeliveryStatus.SKIPPED.value
                log_row.error_message = "Recipient has no phone number."
                await db.flush()
                return log_row
            sms_res = await adapters.sms.send_sms(
                log_row.recipient,
                log_row.body,
                dlt_template_id=dlt_template_id,
            )
            log_row.status = NotificationDeliveryStatus.SENT.value
            log_row.provider_message_id = sms_res.message_id
            log_row.sent_at = now
            await db.flush()
            return log_row

        if ch == NotificationChannel.PUSH.value:
            tokens = [t for t in (device_tokens or []) if t]
            if not tokens:
                log_row.status = NotificationDeliveryStatus.SKIPPED.value
                log_row.error_message = "No registered push device tokens."
                await db.flush()
                return log_row
            last_msg_id: str | None = None
            for token in tokens:
                push_res = await adapters.push.send_push(
                    token=token,
                    title=log_row.subject or "SJB Venue Hub",
                    body=log_row.body,
                    data=push_data,
                )
                last_msg_id = push_res.message_id
            log_row.status = NotificationDeliveryStatus.SENT.value
            log_row.provider_message_id = last_msg_id
            log_row.sent_at = now
            await db.flush()
            return log_row

        log_row.status = NotificationDeliveryStatus.SKIPPED.value
        log_row.error_message = f"Unsupported channel: {ch}"
    except Exception as exc:
        logger.exception("notification_delivery_failed", log_id=str(log_row.id), channel=ch)
        log_row.status = NotificationDeliveryStatus.FAILED.value
        log_row.error_message = str(exc)[:500]
    await db.flush()
    return log_row


async def dispatch_event(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    event: NotificationEvent | str,
    user_id: uuid.UUID | None = None,
    booking_id: uuid.UUID | None = None,
    context: dict[str, Any] | None = None,
    attachments: list[tuple[str, bytes, str]] | None = None,
    now_override: datetime | None = None,
) -> list[NotificationLog]:
    """Render templates, check routing/quiet-hours, persist logs, and dispatch across channels."""
    event_val = str(event)
    await repository.ensure_default_templates_orm(db)

    channels_enabled = await _resolve_channel_matrix(db, redis, event_val)
    now = now_override or utc_now()
    ctx = {**_sample_variables(), **(context or {})}
    # Ensure explicit overrides from caller are used cleanly, blanking sample defaults not in caller if caller passed empty strings
    if context is not None:
        merged_ctx: dict[str, Any] = {k: str(v) if v is not None else "" for k, v in context.items()}
        ctx = merged_ctx

    recipients: list[tuple[User, dict[str, Any]]] = []
    if user_id is not None:
        u, prof = await repository.get_user_with_profile(db, user_id)
        if u is not None:
            recipients.append((u, prof.extra if prof else {}))
    elif event_val in STAFF_NOTIFICATION_EVENTS:
        staff_pairs = await repository.get_staff_recipients_with_permission(db)
        for u, prof in staff_pairs:
            recipients.append((u, prof.extra if prof else {}))

    if not recipients:
        return []

    cta_url = str(ctx.get("pay_link") or ctx.get("invoice_url") or ctx.get("action_url") or "") or None
    cta_label = (
        "Complete Payment"
        if ctx.get("pay_link")
        else ("View Invoice" if ctx.get("invoice_url") else ("View Details" if cta_url else None))
    )

    logs: list[NotificationLog] = []
    for user, extra in recipients:
        prefs = parse_preferences(extra)
        in_quiet = is_within_quiet_hours(now, prefs)
        is_urgent = event_val in URGENT_NOTIFICATION_EVENTS
        raw_devices = extra.get("devices") or []
        device_tokens = [
            str(d.get("token"))
            for d in raw_devices
            if isinstance(d, dict) and d.get("token")
        ]

        render_ctx = {
            "renter_name": user.name,
            **ctx,
        }

        for ch in NotificationChannel:
            if not channels_enabled.get(ch.value, False):
                continue

            tpl = await repository.get_template_for_event(
                db, event=event_val, channel=ch.value, locale="en"
            )
            if tpl is None or not tpl.is_active:
                continue

            subject = render_template_text(tpl.subject, render_ctx) if tpl.subject else None
            body = render_template_text(tpl.body_template, render_ctx)

            if ch == NotificationChannel.EMAIL:
                recipient_addr = user.email or ""
            elif ch == NotificationChannel.SMS:
                recipient_addr = user.phone or ""
            elif ch == NotificationChannel.PUSH:
                recipient_addr = device_tokens[0] if device_tokens else str(user.id)
            else:
                recipient_addr = str(user.id)

            suppressed_reason: str | None = None
            if not is_urgent:
                if event_val in prefs.muted_events:
                    suppressed_reason = "Event muted in user preferences."
                elif ch in prefs.muted_channels:
                    suppressed_reason = f"Channel '{ch.value}' muted in user preferences."
                elif in_quiet and ch in {NotificationChannel.SMS, NotificationChannel.PUSH}:
                    suppressed_reason = "Deferred/skipped during user quiet hours (IST)."

            log_row = NotificationLog(
                user_id=user.id,
                booking_id=booking_id,
                event=event_val,
                channel=ch.value,
                recipient=recipient_addr,
                subject=subject,
                body=body,
                status=(
                    NotificationDeliveryStatus.SKIPPED.value
                    if suppressed_reason
                    else NotificationDeliveryStatus.QUEUED.value
                ),
                error_message=suppressed_reason,
                created_at=now,
            )
            db.add(log_row)
            await db.flush()

            if suppressed_reason is None:
                await deliver_log_entry(
                    db,
                    adapters,
                    log_row,
                    dlt_template_id=tpl.dlt_template_id,
                    device_tokens=device_tokens,
                    cta_url=cta_url,
                    cta_label=cta_label,
                    attachments=attachments if ch == NotificationChannel.EMAIL else None,
                    push_data={
                        "event": event_val,
                        "booking_id": str(booking_id) if booking_id else "",
                    },
                )
            logs.append(log_row)

    return logs


async def enqueue_notification(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    user_id: uuid.UUID | None,
    booking_id: uuid.UUID | None,
    event: str,
    subject: str,
    body: str,
    redis: Redis | None = None,
) -> NotificationLog | None:
    """Compatibility helper invoked by bookings module to persist and deliver a notification."""
    from app.core.redis import get_redis_client

    target_redis = redis or get_redis_client()
    ctx = {
        "booking_ref": "",
        "reason": body,
        "subject_override": subject,
    }
    if user_id is not None:
        user, prof = await repository.get_user_with_profile(db, user_id)
        if user is None:
            return None
        recipient = user.email or user.phone or str(user.id)
        log_row = NotificationLog(
            user_id=user.id,
            booking_id=booking_id,
            event=event,
            channel=(
                NotificationChannel.EMAIL.value
                if user.email
                else NotificationChannel.IN_APP.value
            ),
            recipient=recipient,
            subject=subject,
            body=body,
            status=NotificationDeliveryStatus.QUEUED.value,
        )
        db.add(log_row)
        await db.flush()
        device_tokens = [
            str(d.get("token"))
            for d in ((prof.extra if prof else {}).get("devices") or [])
            if isinstance(d, dict) and d.get("token")
        ]
        await deliver_log_entry(db, adapters, log_row, device_tokens=device_tokens)
        return log_row

    logs = await dispatch_event(
        db,
        target_redis,
        adapters,
        event=event,
        user_id=user_id,
        booking_id=booking_id,
        context=ctx,
    )
    return logs[0] if logs else None


async def list_my_notifications(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    unread_only: bool = False,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[NotificationLogRead]:
    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_in_app_notifications(
        db,
        user_id=user_id,
        unread_only=unread_only,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last = page_rows[-1]
        next_cursor = encode_cursor({"created_at": last.created_at.isoformat(), "id": str(last.id)})
    return CursorPage[NotificationLogRead](
        items=[NotificationLogRead.model_validate(r) for r in page_rows],
        next_cursor=next_cursor,
    )


async def get_unread_count(db: AsyncSession, *, user_id: uuid.UUID) -> int:
    return await repository.count_unread_in_app(db, user_id=user_id)


async def mark_notification_read(
    db: AsyncSession, *, notification_id: uuid.UUID, user_id: uuid.UUID
) -> NotificationLogRead:
    row = await repository.get_user_notification(
        db, notification_id=notification_id, user_id=user_id
    )
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Notification not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    if row.read_at is None:
        row.read_at = utc_now()
        await db.commit()
        await db.refresh(row)
    return NotificationLogRead.model_validate(row)


async def mark_all_read(db: AsyncSession, *, user_id: uuid.UUID) -> int:
    count = await repository.mark_all_in_app_read(db, user_id=user_id, now=utc_now())
    await db.commit()
    return count


async def get_preferences(db: AsyncSession, *, user_id: uuid.UUID) -> NotificationPreferencesPayload:
    _, profile = await repository.get_user_with_profile(db, user_id)
    return parse_preferences(profile.extra if profile else None)


async def update_preferences(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    payload: NotificationPreferencesPayload,
) -> NotificationPreferencesPayload:
    profile = await repository.get_or_create_profile(db, user_id)
    extra = dict(profile.extra or {})
    extra["notification_preferences"] = payload.model_dump(mode="json")
    profile.extra = extra
    await db.commit()
    return payload


async def register_device(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    payload: DeviceRegisterRequest,
) -> list[DeviceRead]:
    profile = await repository.get_or_create_profile(db, user_id)
    extra = dict(profile.extra or {})
    existing = [d for d in (extra.get("devices") or []) if isinstance(d, dict)]
    filtered = [d for d in existing if d.get("token") != payload.token]
    entry = {
        "token": payload.token,
        "platform": payload.platform,
        "device_name": payload.device_name,
        "registered_at": utc_now().isoformat(),
    }
    updated = [entry, *filtered][:10]
    extra["devices"] = updated
    profile.extra = extra
    await db.commit()
    return [
        DeviceRead(
            token=str(d["token"]),
            platform=cast(Literal["android", "ios", "web"], d["platform"]),
            device_name=d.get("device_name"),
            registered_at=str(d["registered_at"]),
        )
        for d in updated
    ]


async def unregister_device(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    token: str,
) -> None:
    profile = await repository.get_or_create_profile(db, user_id)
    extra = dict(profile.extra or {})
    existing = [d for d in (extra.get("devices") or []) if isinstance(d, dict)]
    extra["devices"] = [d for d in existing if d.get("token") != token]
    profile.extra = extra
    await db.commit()


async def list_templates(
    db: AsyncSession, *, event: str | None = None, channel: str | None = None
) -> NotificationTemplateListResponse:
    await repository.ensure_default_templates_orm(db)
    await db.commit()
    rows = await repository.list_templates(db, event=event, channel=channel)
    return NotificationTemplateListResponse(
        templates=[_template_to_read(r) for r in rows],
        variables_catalogue=[
            NotificationVariableRead(name=v["name"], description=v["description"])
            for v in NOTIFICATION_VARIABLES_CATALOGUE
        ],
    )


async def update_template(
    db: AsyncSession,
    *,
    actor: User,
    template_id: uuid.UUID,
    payload: NotificationTemplateUpdateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> NotificationTemplateRead:
    await repository.ensure_default_templates_orm(db)
    row = await repository.get_template_by_id(db, template_id)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Notification template not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    if payload.subject is not None:
        validate_template_syntax(payload.subject)
    validate_template_syntax(payload.body_template)

    before = {
        "subject": row.subject,
        "body_template": row.body_template,
        "dlt_template_id": row.dlt_template_id,
        "is_active": row.is_active,
    }
    if payload.subject is not None:
        row.subject = payload.subject
    row.body_template = payload.body_template
    if payload.dlt_template_id is not None:
        row.dlt_template_id = payload.dlt_template_id
    if payload.is_active is not None:
        row.is_active = payload.is_active
    row.updated_by = actor.id

    await audit_service.log(
        db,
        actor,
        "notification_template.update",
        "notification_template",
        row.id,
        before=before,
        after={
            "subject": row.subject,
            "body_template": row.body_template,
            "dlt_template_id": row.dlt_template_id,
            "is_active": row.is_active,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(row)
    return _template_to_read(row)


async def preview_template(
    db: AsyncSession,
    *,
    template_id: uuid.UUID,
    payload: NotificationTemplatePreviewRequest,
) -> NotificationTemplatePreviewResponse:
    await repository.ensure_default_templates_orm(db)
    row = await repository.get_template_by_id(db, template_id)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Notification template not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    if payload.subject is not None:
        validate_template_syntax(payload.subject)
    validate_template_syntax(payload.body_template)

    ctx = {**_sample_variables(), **payload.variables}
    subject = render_template_text(payload.subject, ctx) if payload.subject else None
    body_text = render_template_text(payload.body_template, ctx)
    body_html: str | None = None
    if row.channel == NotificationChannel.EMAIL.value:
        body_html = render_branded_email_html(
            subject=subject or "SJB Venue Hub",
            body_text=body_text,
            cta_url=ctx.get("action_url"),
            cta_label="Open SJB Venue Hub",
        )
    return NotificationTemplatePreviewResponse(
        subject=subject,
        body_text=body_text,
        body_html=body_html,
    )


async def test_send_template(
    db: AsyncSession,
    adapters: AdapterRegistry,
    *,
    actor: User,
    template_id: uuid.UUID,
    payload: NotificationTemplateTestSendRequest,
) -> NotificationTestSendResponse:
    await repository.ensure_default_templates_orm(db)
    row = await repository.get_template_by_id(db, template_id)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Notification template not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    ctx = {**_sample_variables(), **payload.variables}
    subject = render_template_text(row.subject, ctx) if row.subject else None
    body = render_template_text(row.body_template, ctx)

    ch = NotificationChannel(row.channel)
    if ch == NotificationChannel.EMAIL:
        recipient = str(payload.recipient_email or actor.email or "admin@sjbit.local")
    elif ch == NotificationChannel.SMS:
        recipient = str(payload.recipient_phone or actor.phone or "+919900000000")
    elif ch == NotificationChannel.PUSH:
        recipient = str(payload.recipient_device_token or f"test_device_{actor.id.hex[:8]}")
    else:
        recipient = str(actor.id)

    log_row = NotificationLog(
        user_id=actor.id,
        booking_id=None,
        event=row.event,
        channel=row.channel,
        recipient=recipient,
        subject=subject,
        body=body,
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    db.add(log_row)
    await db.flush()

    await deliver_log_entry(
        db,
        adapters,
        log_row,
        dlt_template_id=row.dlt_template_id,
        device_tokens=[recipient] if ch == NotificationChannel.PUSH else None,
        cta_url=ctx.get("action_url"),
        cta_label="View in SJB Venue Hub",
    )
    await db.commit()
    return NotificationTestSendResponse(
        status=NotificationDeliveryStatus(log_row.status),
        channel=ch,
        event=NotificationEvent(row.event),
        provider_message_id=log_row.provider_message_id,
        recipient=recipient,
    )


async def list_admin_logs(
    db: AsyncSession,
    *,
    event: str | None = None,
    channel: str | None = None,
    delivery_status: str | None = None,
    booking_id: uuid.UUID | None = None,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[NotificationLogRead]:
    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_admin_logs(
        db,
        event=event,
        channel=channel,
        delivery_status=delivery_status,
        booking_id=booking_id,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last = page_rows[-1]
        next_cursor = encode_cursor({"created_at": last.created_at.isoformat(), "id": str(last.id)})
    return CursorPage[NotificationLogRead](
        items=[NotificationLogRead.model_validate(r) for r in page_rows],
        next_cursor=next_cursor,
    )
