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
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings, get_settings
from app.core.database import new_uuid7
from app.core.enums import (
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
    StaffRoleName,
    UserRoleType,
)
from app.core.errors import AppError
from app.core.logging import get_logger
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.models.venues import Venue
from app.core.money import format_inr
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.publishing import (
    EntityPublishingService,
    entity_storage_key,
    invalidate_caches,
)
from app.core.time import to_ist, utc_now
from app.modules.audit import service as audit_service
from app.modules.notifications import repository
from app.modules.notifications.defaults import (
    NOTIFICATION_VARIABLES_CATALOGUE,
    STAFF_NOTIFICATION_EVENTS,
    URGENT_NOTIFICATION_EVENTS,
)
from app.modules.notifications.hod_resolver import (
    CANONICAL_DEPARTMENT_HODS,
    PAYMENT_SMS_EVENTS,
    classify_venue_sms_scope,
    list_all_hod_targets_from_db,
    normalize_e164_phone,
    resolve_department_hods_from_db,
    resolve_effective_venue_hod_target,
    resolve_management_phones_from_db,
    resolve_principal_phones_from_db,
    resolve_venue_hod_target,
    resolve_venue_sms_targets,
)
from app.modules.notifications.schemas import (
    BroadcastCreateRequest,
    BroadcastHistoryItem,
    BroadcastHistoryResponse,
    BroadcastResponse,
    BroadcastSmsPreviewRequest,
    BroadcastSmsPreviewResponse,
    BroadcastTargetRead,
    DepartmentHodContactRead,
    DeviceRead,
    DeviceRegisterRequest,
    HodDirectoryResponse,
    HodDirectoryUpdateRequest,
    HodVenueContactRead,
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
    SmsRoutingSummaryRead,
)
from app.modules.notifications.sms_formatter import format_sms_message
from app.modules.realtime import service as realtime_service
from app.modules.settings import repository as settings_repository
from app.modules.settings import service as settings_service
from app.workers.jobs.sms_queue import enqueue_sms_delivery, trigger_sms_drain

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


def _optional_var_defaults() -> dict[str, str]:
    return {
        "renter_name": "",
        "venue": "",
        "date": "",
        "amount": "",
        "deadline": "",
        "booking_ref": "",
        "pay_link": "",
        "reason": "",
        "invoice_number": "",
        "invoice_url": "",
        "refund_amount": "",
        "deposit_amount": "",
        "deductions_summary": "",
        "conditions": "",
        "callback_slot": "",
        "meeting_link": "",
        "hours_waiting": "",
        "action_url": "",
    }


def _log_to_read(
    row: NotificationLog, *, booking_reference: str | None = None
) -> NotificationLogRead:
    return NotificationLogRead(
        id=row.id,
        user_id=row.user_id,
        booking_id=row.booking_id,
        booking_reference=booking_reference,
        event=row.event,
        channel=row.channel,
        recipient=row.recipient,
        subject=row.subject,
        body=row.body,
        status=row.status,
        provider_message_id=row.provider_message_id,
        error_message=row.error_message,
        read_at=row.read_at,
        sent_at=row.sent_at,
        created_at=row.created_at,
    )


async def _publish_in_app_realtime(
    redis: Redis | None,
    *,
    log_row: NotificationLog,
    booking_ref: str | None = None,
) -> None:
    if redis is None or log_row.user_id is None:
        return
    try:
        await realtime_service.publish_staff_event(
            redis,
            event_type="notification.created",
            payload={
                "notification_id": str(log_row.id),
                "target_user_id": str(log_row.user_id),
                "event": log_row.event,
                "booking_id": str(log_row.booking_id) if log_row.booking_id else None,
                "booking_ref": booking_ref or None,
                "subject": log_row.subject,
                "body": log_row.body,
                "created_at": log_row.created_at.isoformat(),
            },
            actor_id=log_row.user_id,
        )
    except Exception:
        logger.warning("realtime_notification_publish_failed", notification_id=str(log_row.id))


async def _resolve_channel_matrix(
    db: AsyncSession, redis: Redis | None, event_val: str
) -> dict[str, bool]:
    if redis is not None:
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
    redis: Redis | None,
    adapters: AdapterRegistry,
    *,
    event: NotificationEvent | str,
    user_id: uuid.UUID | None = None,
    booking_id: uuid.UUID | None = None,
    venue_id: uuid.UUID | None = None,
    target_roles: list[str] | None = None,
    context: dict[str, Any] | None = None,
    attachments: list[tuple[str, bytes, str]] | None = None,
    now_override: datetime | None = None,
    settings: Settings | None = None,
) -> list[NotificationLog]:
    """Render templates, check routing/quiet-hours, persist logs, and dispatch across channels."""
    cfg = settings or get_settings()
    event_val = str(event)
    await repository.ensure_default_templates_orm(db)

    channels_enabled = await _resolve_channel_matrix(db, redis, event_val)
    now = now_override or utc_now()
    ctx: dict[str, Any] = {
        **_optional_var_defaults(),
        **{k: str(v) if v is not None else "" for k, v in (context or {}).items()},
    }

    resolved_venue_id = venue_id
    if resolved_venue_id is None and booking_id is not None:
        resolved_venue_id = (
            await db.execute(select(Booking.venue_id).where(Booking.id == booking_id))
        ).scalar_one_or_none()

    recipients: list[tuple[User, dict[str, Any]]] = []
    if user_id is not None:
        u, prof = await repository.get_user_with_profile(db, user_id)
        if u is not None:
            recipients.append((u, prof.extra if prof else {}))
    elif event_val in STAFF_NOTIFICATION_EVENTS or target_roles:
        staff_pairs = await repository.get_staff_recipients_with_permission(
            db,
            venue_id=resolved_venue_id,
            target_roles=target_roles,
        )
        for u, prof in staff_pairs:
            recipients.append((u, prof.extra if prof else {}))

    is_staff_event = event_val in STAFF_NOTIFICATION_EVENTS or bool(target_roles)
    skip_escalation_sms = str((context or {}).get("skip_escalation_sms") or "").lower() in {
        "1",
        "true",
        "yes",
    }
    escalation_targets: list[tuple[str, str, str]] = []
    if is_staff_event and user_id is None and not skip_escalation_sms:
        esc_principals = await resolve_principal_phones_from_db(db, redis, cfg)
        esc_managements = await resolve_management_phones_from_db(db, redis, cfg)
        if target_roles:
            if StaffRoleName.PRINCIPAL.value in target_roles:
                for p in esc_principals:
                    escalation_targets.append(("Principal", p, "principal"))
            if StaffRoleName.ADMINISTRATION.value in target_roles:
                for p in esc_managements:
                    escalation_targets.append(("College Management", p, "management"))
        else:
            for p in esc_principals:
                escalation_targets.append(("Principal", p, "principal"))
            for p in esc_managements:
                escalation_targets.append(("College Management", p, "management"))

    if not recipients and not escalation_targets:
        return []

    cta_url = str(ctx.get("pay_link") or ctx.get("invoice_url") or ctx.get("action_url") or "") or None
    cta_label = (
        "Complete Payment"
        if ctx.get("pay_link")
        else ("View Invoice" if ctx.get("invoice_url") else ("View Details" if cta_url else None))
    )

    logs: list[NotificationLog] = []
    sms_queued_any = False
    seen_staff_sms_phones: set[str] = set()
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
            **ctx,
            "renter_name": ctx.get("renter_name") or user.name,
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
                recipient_addr = normalize_e164_phone(user.phone) or (user.phone or "")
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

            if ch == NotificationChannel.SMS and suppressed_reason is None:
                if not recipient_addr:
                    suppressed_reason = "Recipient has no phone number."
                else:
                    sms_res = await format_sms_message(
                        adapters,
                        cfg,
                        recipient_role="staff" if is_staff_event else "renter",
                        event=event_val,
                        facts={
                            **render_ctx,
                            "venue_short": render_ctx.get("venue") or "",
                            "date_ist": render_ctx.get("date") or "",
                            "status_label": event_val.replace("_", " ").title(),
                            "message": body,
                        },
                    )
                    body = sms_res.text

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
                if ch == NotificationChannel.SMS:
                    seen_staff_sms_phones.add(recipient_addr)
                    if redis is not None:
                        await enqueue_sms_delivery(
                            redis,
                            log_id=log_row.id,
                            phone=recipient_addr,
                            message=body,
                            recipient_label=user.name,
                        )
                        sms_queued_any = True
                    else:
                        await deliver_log_entry(
                            db,
                            adapters,
                            log_row,
                            dlt_template_id=tpl.dlt_template_id,
                        )
                else:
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
                    if (
                        ch == NotificationChannel.IN_APP
                        and log_row.status == NotificationDeliveryStatus.DELIVERED.value
                    ):
                        await _publish_in_app_realtime(
                            redis,
                            log_row=log_row,
                            booking_ref=str(ctx.get("booking_ref") or ""),
                        )
            logs.append(log_row)

    if escalation_targets:
        esc_sms_by_role: dict[str, str] = {}
        for esc_label, esc_phone, esc_role in escalation_targets:
            if not esc_phone or esc_phone in seen_staff_sms_phones:
                continue
            seen_staff_sms_phones.add(esc_phone)
            esc_sms_body = esc_sms_by_role.get(esc_role)
            if esc_sms_body is None:
                esc_sms_res = await format_sms_message(
                    adapters,
                    cfg,
                    recipient_role=esc_role,
                    event=event_val,
                    facts={
                        **ctx,
                        "venue_short": ctx.get("venue") or "",
                        "date_ist": ctx.get("date") or "",
                        "status_label": event_val.replace("_", " ").title(),
                        "message": str(ctx.get("reason") or ctx.get("subject_override") or ""),
                    },
                )
                esc_sms_body = esc_sms_res.text
                esc_sms_by_role[esc_role] = esc_sms_body

            esc_log = NotificationLog(
                user_id=None,
                booking_id=booking_id,
                event=event_val,
                channel=NotificationChannel.SMS.value,
                recipient=esc_phone,
                subject=str(ctx.get("subject_override") or f"Staff Escalation: {event_val}"),
                body=esc_sms_body,
                status=NotificationDeliveryStatus.QUEUED.value,
                created_at=now,
            )
            db.add(esc_log)
            await db.flush()
            if redis is not None:
                await enqueue_sms_delivery(
                    redis,
                    log_id=esc_log.id,
                    phone=esc_phone,
                    message=esc_sms_body,
                    recipient_label=esc_label,
                )
                sms_queued_any = True
            else:
                await deliver_log_entry(db, adapters, esc_log)
            logs.append(esc_log)

    if sms_queued_any:
        await trigger_sms_drain(cfg)

    return logs


async def dispatch_role_routed_sms_alerts(
    db: AsyncSession,
    adapters: AdapterRegistry,
    redis: Redis | None,
    settings: Settings | None = None,
    *,
    booking: Booking,
    venue: Venue,
    renter: User | None,
    event: NotificationEvent | str,
    status_label: str,
    amount_paise: int | None = None,
    payer_org: str | None = None,
) -> list[NotificationLog]:
    """Resolve role-routed SMS targets (Principal, Management, Dept HOD) and queue <=160-char alerts."""
    cfg = settings or get_settings()
    targets = await resolve_venue_sms_targets(
        venue,
        db,
        cfg,
        event_type=event,
        redis=redis,
    )
    if not targets:
        return []

    starts_ist = to_ist(booking.starts_at)
    ends_ist = to_ist(booking.ends_at)
    date_ist = f"{starts_ist.strftime('%d %b %H:%M')}-{ends_ist.strftime('%H:%M')}"
    ed = booking.event_details or {}
    event_title = str(ed.get("title") or ed.get("event_name") or "").strip()

    org_from_ed = str(ed.get("billing_name") or ed.get("organisation") or "").strip()
    prof_org = ""
    if not payer_org and not org_from_ed and renter is not None:
        prof_org_val = (
            await db.execute(select(Profile.organisation).where(Profile.user_id == renter.id))
        ).scalar_one_or_none()
        prof_org = str(prof_org_val or "").strip()

    effective_org = (payer_org or org_from_ed or prof_org).strip()
    renter_name = renter.name if renter is not None else "Guest"
    if effective_org and effective_org.lower() != renter_name.lower():
        renter_or_org = f"{renter_name} ({effective_org})"
    else:
        renter_or_org = effective_org or renter_name

    ev_norm = str(event or "").strip().lower()
    effective_amount = int(amount_paise) if amount_paise is not None else int(booking.total_paise or 0)
    amount_str = (
        format_inr(effective_amount)
        if (effective_amount > 0 or ev_norm in PAYMENT_SMS_EVENTS)
        else ""
    )

    facts: dict[str, Any] = {
        "venue_short": venue.name,
        "venue": venue.name,
        "status_label": status_label,
        "event_title": event_title,
        "renter_or_org": renter_or_org,
        "date_ist": date_ist,
        "booking_ref": booking.reference,
        "amount": amount_str,
    }

    formatted_by_role: dict[str, str] = {}
    logs: list[NotificationLog] = []
    sms_queued_any = False
    now = utc_now()

    for target in targets:
        sms_text = formatted_by_role.get(target.role)
        if sms_text is None:
            formatted = await format_sms_message(
                adapters,
                cfg,
                recipient_role=target.role,
                event=str(event),
                facts=facts,
            )
            sms_text = formatted.text
            formatted_by_role[target.role] = sms_text

        subj_prefix = {
            "principal": "Principal Alert",
            "management": "Management Alert",
            "hod": "HOD Alert",
        }.get(target.role, "Staff Alert")

        log_row = NotificationLog(
            user_id=None,
            booking_id=booking.id,
            event=str(event),
            channel=NotificationChannel.SMS.value,
            recipient=target.phone,
            subject=f"{subj_prefix}: {venue.name} ({booking.reference})",
            body=sms_text,
            status=NotificationDeliveryStatus.QUEUED.value,
            created_at=now,
        )
        db.add(log_row)
        await db.flush()

        if redis is not None:
            await enqueue_sms_delivery(
                redis,
                log_id=log_row.id,
                phone=target.phone,
                message=sms_text,
                recipient_label=target.name,
            )
            sms_queued_any = True
        else:
            await deliver_log_entry(db, adapters, log_row)
        logs.append(log_row)

    if sms_queued_any:
        await trigger_sms_drain(cfg)

    return logs


async def dispatch_hod_sms_alert(
    db: AsyncSession,
    adapters: AdapterRegistry,
    redis: Redis | None,
    settings: Settings | None = None,
    *,
    booking: Booking,
    venue: Venue,
    renter: User | None,
    event: NotificationEvent | str,
    status_label: str,
) -> NotificationLog | None:
    """Resolve role-routed SMS targets, format <=160-char SMS, log queued entries, and enqueue FIFO delivery."""
    logs = await dispatch_role_routed_sms_alerts(
        db,
        adapters,
        redis,
        settings,
        booking=booking,
        venue=venue,
        renter=renter,
        event=event,
        status_label=status_label,
    )
    return logs[0] if logs else None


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
        last_log, _ = page_rows[-1]
        next_cursor = encode_cursor(
            {"created_at": last_log.created_at.isoformat(), "id": str(last_log.id)}
        )
    return CursorPage[NotificationLogRead](
        items=[_log_to_read(log_row, booking_reference=b_ref) for log_row, b_ref in page_rows],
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
    b_ref = (
        await repository.get_booking_reference(db, row.booking_id)
        if row.booking_id is not None
        else None
    )
    return _log_to_read(row, booking_reference=b_ref)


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
        recipient = str(payload.recipient_email or actor.email or "principal@sjbit.edu.in")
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
        last_log, _ = page_rows[-1]
        next_cursor = encode_cursor(
            {"created_at": last_log.created_at.isoformat(), "id": str(last_log.id)}
        )
    return CursorPage[NotificationLogRead](
        items=[_log_to_read(log_row, booking_reference=b_ref) for log_row, b_ref in page_rows],
        next_cursor=next_cursor,
    )


async def preview_broadcast_sms(
    adapters: AdapterRegistry,
    settings: Settings,
    *,
    payload: BroadcastSmsPreviewRequest,
) -> BroadcastSmsPreviewResponse:
    """Preview an <=160-char GSM-7 broadcast SMS (with optional Grok AI condensation)."""
    res = await format_sms_message(
        adapters if payload.use_ai_condense else None,
        settings,
        recipient_role="broadcast",
        event="broadcast",
        facts={
            "title": payload.title,
            "message": payload.message,
            **payload.event_context,
        },
    )
    return BroadcastSmsPreviewResponse(
        sms_text=res.text,
        char_count=res.char_count,
        used_llm=res.used_llm,
    )


async def send_broadcast(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    settings: Settings,
    *,
    actor: User,
    payload: BroadcastCreateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> BroadcastResponse:
    """Send Principal/Admin custom in-app SSE push + serialized <=160-char SMS broadcast."""
    if not payload.send_in_app and not payload.send_sms:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Enable at least one channel (send_in_app or send_sms).",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    user_targets: list[User] = []
    phone_only_targets: list[tuple[str, str]] = []

    if payload.audience == "all_renters":
        pairs = await repository.list_active_users_by_role(db, UserRoleType.RENTER.value)
        user_targets = [u for u, _p in pairs]
    elif payload.audience == "all_staff":
        pairs = await repository.list_active_users_by_role(db, UserRoleType.STAFF.value)
        user_targets = [u for u, _p in pairs]
    elif payload.audience == "hods":
        hod_targets = await list_all_hod_targets_from_db(db, redis, settings)
        phone_only_targets = [(t.label or t.name, t.phone) for t in hod_targets]
    elif payload.audience == "venue_hod":
        if payload.venue_id is None:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "venue_id is required when audience is 'venue_hod'.",
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        venue = (
            await db.execute(
                select(Venue).where(Venue.id == payload.venue_id, Venue.archived_at.is_(None))
            )
        ).scalar_one_or_none()
        if venue is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                "Venue not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )
        hod = await resolve_effective_venue_hod_target(venue, db, redis, settings)
        if hod is not None:
            phone_only_targets = [(hod.label or hod.name, hod.phone)]

    seen_phone_only: set[str] = {p for _, p in phone_only_targets}
    custom_phone_count = 0
    for raw_phone in payload.custom_phones:
        stripped = str(raw_phone).strip()
        if not stripped:
            continue
        norm = normalize_e164_phone(stripped)
        if norm is None:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                f"Invalid phone number in custom_phones: '{stripped}'.",
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        custom_phone_count += 1
        if norm not in seen_phone_only:
            seen_phone_only.add(norm)
            phone_only_targets.append((norm, norm))

    if payload.audience == "custom_phones" and custom_phone_count == 0:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Provide at least one valid phone number in custom_phones.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    sms_formatted = await format_sms_message(
        adapters if payload.use_ai_condense else None,
        settings,
        recipient_role="broadcast",
        event="broadcast",
        facts={"title": payload.title, "message": payload.message},
    )

    broadcast_id = new_uuid7()
    now = utc_now()
    in_app_count = 0
    sms_queued_count = 0
    seen_sms_phones: set[str] = set()
    targets_out: list[BroadcastTargetRead] = []
    in_app_logs_to_publish: list[NotificationLog] = []

    for user in user_targets:
        channels_used: list[str] = []
        if payload.send_in_app:
            in_app_log = NotificationLog(
                user_id=user.id,
                booking_id=None,
                event="broadcast",
                channel=NotificationChannel.IN_APP.value,
                recipient=str(user.id),
                subject=payload.title,
                body=payload.message,
                status=NotificationDeliveryStatus.DELIVERED.value,
                provider_message_id=f"broadcast_{broadcast_id.hex[:12]}",
                sent_at=now,
                created_at=now,
            )
            db.add(in_app_log)
            await db.flush()
            in_app_logs_to_publish.append(in_app_log)
            in_app_count += 1
            channels_used.append(NotificationChannel.IN_APP.value)

        norm_phone = normalize_e164_phone(user.phone)
        if payload.send_sms and norm_phone and norm_phone not in seen_sms_phones:
            seen_sms_phones.add(norm_phone)
            sms_log = NotificationLog(
                user_id=user.id,
                booking_id=None,
                event="broadcast",
                channel=NotificationChannel.SMS.value,
                recipient=norm_phone,
                subject=payload.title,
                body=sms_formatted.text,
                status=NotificationDeliveryStatus.QUEUED.value,
                created_at=now,
            )
            db.add(sms_log)
            await db.flush()
            await enqueue_sms_delivery(
                redis,
                log_id=sms_log.id,
                phone=norm_phone,
                message=sms_formatted.text,
                recipient_label=user.name,
            )
            sms_queued_count += 1
            channels_used.append(NotificationChannel.SMS.value)

        if channels_used:
            targets_out.append(
                BroadcastTargetRead(
                    label=user.name,
                    phone=norm_phone,
                    user_id=user.id,
                    channels=channels_used,
                )
            )

    for label, phone in phone_only_targets:
        if not payload.send_sms or phone in seen_sms_phones:
            continue
        seen_sms_phones.add(phone)
        sms_log = NotificationLog(
            user_id=None,
            booking_id=None,
            event="broadcast",
            channel=NotificationChannel.SMS.value,
            recipient=phone,
            subject=payload.title,
            body=sms_formatted.text,
            status=NotificationDeliveryStatus.QUEUED.value,
            created_at=now,
        )
        db.add(sms_log)
        await db.flush()
        await enqueue_sms_delivery(
            redis,
            log_id=sms_log.id,
            phone=phone,
            message=sms_formatted.text,
            recipient_label=label,
        )
        sms_queued_count += 1
        targets_out.append(
            BroadcastTargetRead(
                label=label,
                phone=phone,
                user_id=None,
                channels=[NotificationChannel.SMS.value],
            )
        )

    await audit_service.log(
        db,
        actor,
        "notifications.broadcast",
        "notification_broadcast",
        broadcast_id,
        after={
            "broadcast_id": str(broadcast_id),
            "title": payload.title,
            "message": payload.message,
            "audience": payload.audience,
            "venue_id": str(payload.venue_id) if payload.venue_id else None,
            "in_app_count": in_app_count,
            "sms_queued_count": sms_queued_count,
            "sms_preview": sms_formatted.text,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()

    for log_row in in_app_logs_to_publish:
        await _publish_in_app_realtime(redis, log_row=log_row)

    if sms_queued_count > 0:
        await trigger_sms_drain(settings)

    return BroadcastResponse(
        broadcast_id=broadcast_id,
        in_app_count=in_app_count,
        sms_queued_count=sms_queued_count,
        sms_preview=sms_formatted.text,
        targets=targets_out,
    )


async def list_broadcasts(
    db: AsyncSession,
    *,
    limit: int = 30,
) -> BroadcastHistoryResponse:
    rows = await repository.list_broadcast_audit_logs(db, limit=limit)
    items: list[BroadcastHistoryItem] = []
    for row in rows:
        after = row.after if isinstance(row.after, dict) else {}
        items.append(
            BroadcastHistoryItem(
                id=row.id,
                broadcast_id=str(after.get("broadcast_id") or row.entity_id or ""),
                actor_id=row.actor_id,
                actor_role=row.actor_role,
                title=str(after.get("title") or ""),
                message=str(after.get("message") or ""),
                audience=str(after.get("audience") or ""),
                in_app_count=int(after.get("in_app_count") or 0),
                sms_queued_count=int(after.get("sms_queued_count") or 0),
                sms_preview=str(after.get("sms_preview") or ""),
                created_at=row.created_at,
            )
        )
    return BroadcastHistoryResponse(items=items)


def _normalize_optional_phone(raw: str | None, field_label: str) -> str | None:
    if raw is None:
        return None
    stripped = raw.strip()
    if not stripped:
        return None
    norm = normalize_e164_phone(stripped)
    if norm is None:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            f"Invalid phone number for {field_label}: '{stripped}'.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )
    return norm


def _normalize_phone_list_payload(raw_list: list[str], field_label: str) -> list[str]:
    normalized: list[str] = []
    for idx, raw in enumerate(raw_list):
        norm = _normalize_optional_phone(raw, f"{field_label}[{idx}]")
        if norm and norm not in normalized:
            normalized.append(norm)
    return normalized


async def get_hod_directory(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
) -> HodDirectoryResponse:
    """Return active venues, department HODs, Principal/Management phones, and SMS routing summary."""
    venues = list(
        (
            await db.execute(
                select(Venue)
                .where(Venue.archived_at.is_(None))
                .order_by(Venue.sort_order.asc(), Venue.name.asc())
            )
        )
        .scalars()
        .all()
    )
    principal_phones = await resolve_principal_phones_from_db(db, redis, settings)
    management_phones = await resolve_management_phones_from_db(db, redis, settings)
    dept_hods_map = await resolve_department_hods_from_db(db, redis, settings)

    principal_phone = principal_phones[0] if principal_phones else None
    admin_office_phone = management_phones[0] if management_phones else None

    venue_dept_fallback: dict[str, Venue] = {}
    for v in venues:
        cls = classify_venue_sms_scope(v)
        if cls.is_dept_seminar:
            for code in cls.department_codes:
                venue_dept_fallback.setdefault(code, v)

    dept_entries: list[DepartmentHodContactRead] = []
    seen_codes: set[str] = set()
    for code, default_label in CANONICAL_DEPARTMENT_HODS:
        seen_codes.add(code)
        stored = dept_hods_map.get(code)
        if not stored and code == "CSE":
            stored = dept_hods_map.get("CSC")
        if stored and stored.get("phone"):
            dept_entries.append(
                DepartmentHodContactRead(
                    department_code=code,
                    label=stored.get("label") or default_label,
                    hod_name=stored.get("name") or None,
                    hod_phone=stored.get("phone") or None,
                    hod_email=stored.get("email") or None,
                )
            )
        else:
            fallback_venue = venue_dept_fallback.get(code)
            fallback_target = (
                resolve_venue_hod_target(fallback_venue, settings)
                if fallback_venue is not None
                else None
            )
            dept_entries.append(
                DepartmentHodContactRead(
                    department_code=code,
                    label=(stored or {}).get("label") or default_label,
                    hod_name=(stored or {}).get("name")
                    or (fallback_target.name if fallback_target else None),
                    hod_phone=fallback_target.phone if fallback_target else None,
                    hod_email=(stored or {}).get("email")
                    or (fallback_target.email if fallback_target else None),
                )
            )

    for code, entry in sorted(dept_hods_map.items()):
        if code in seen_codes or (code == "CSC" and "CSE" in seen_codes and not entry.get("phone")):
            continue
        seen_codes.add(code)
        dept_entries.append(
            DepartmentHodContactRead(
                department_code=code,
                label=entry.get("label") or f"{code} HOD",
                hod_name=entry.get("name") or None,
                hod_phone=entry.get("phone") or None,
                hod_email=entry.get("email") or None,
            )
        )

    routing_summary: list[SmsRoutingSummaryRead] = []
    for v in venues:
        cls = classify_venue_sms_scope(v)
        targets = await resolve_venue_sms_targets(
            v, db, settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis
        )
        p_list = [t.phone for t in targets if t.role == "principal"]
        m_list = [t.phone for t in targets if t.role == "management"]
        h_list = [t.phone for t in targets if t.role == "hod"]
        dept_label = v.department_code or (cls.department_codes[0] if cls.department_codes else None)
        if cls.is_dept_seminar:
            desc = (
                f"Principal + College Management + {dept_label or 'Department'} HOD"
                if h_list
                else f"Principal + College Management (configure {dept_label or 'Department'} HOD)"
            )
        else:
            desc = "Principal + College Management only"
        routing_summary.append(
            SmsRoutingSummaryRead(
                scope="venue",
                venue_id=v.id,
                venue_slug=v.slug,
                venue_name=v.name,
                classification="dept_seminar" if cls.is_dept_seminar else "campus_wide",
                department_code=dept_label,
                principal_phones=p_list,
                management_phones=m_list,
                hod_phones=h_list,
                recipients_description=desc,
            )
        )

    routing_summary.append(
        SmsRoutingSummaryRead(
            scope="payment_alerts",
            venue_id=None,
            venue_slug=None,
            venue_name="All Payment, Refund & Deposit Alerts",
            classification="payments",
            department_code=None,
            principal_phones=principal_phones,
            management_phones=management_phones,
            hod_phones=[],
            recipients_description="Principal + College Management only (HODs excluded)",
        )
    )

    return HodDirectoryResponse(
        venues=[
            HodVenueContactRead(
                venue_id=v.id,
                slug=v.slug,
                name=v.name,
                department_code=v.department_code,
                hod_name=v.hod_name,
                hod_phone=v.hod_phone,
                hod_email=v.hod_email,
            )
            for v in venues
        ],
        principal_phone=principal_phone,
        admin_office_phone=admin_office_phone,
        principal_phones=principal_phones,
        management_phones=management_phones,
        department_hods=dept_entries,
        routing_summary=routing_summary,
    )


async def _sync_venue_hod_content_blocks(db: AsyncSession, venue: Venue) -> None:
    storage_key = entity_storage_key("venue", venue.id)
    for block in (
        await EntityPublishingService.get_draft_row(db, storage_key),
        await EntityPublishingService.get_published_row(db, storage_key),
    ):
        if block is not None and isinstance(block.content, dict):
            block.content = {
                **block.content,
                "department_code": venue.department_code,
                "hod_name": venue.hod_name,
                "hod_phone": venue.hod_phone,
                "hod_email": venue.hod_email,
            }


async def update_hod_directory(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    actor: User,
    payload: HodDirectoryUpdateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> HodDirectoryResponse:
    """Update venue/department HOD routing fields and Principal/Management SMS phone lists."""
    setting_keys_updated: list[str] = []
    venue_cache_keys: list[str] = []

    if "principal_phones" in payload.model_fields_set and payload.principal_phones is not None:
        norm_principals = _normalize_phone_list_payload(
            payload.principal_phones, "principal_phones"
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.principal_phones",
            value=norm_principals,
            updated_by=actor.id,
            change_note="Updated via HOD directory",
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.principal_phone",
            value=norm_principals[0] if norm_principals else "",
            updated_by=actor.id,
            change_note="Synced from principal_phones via HOD directory",
        )
        setting_keys_updated.extend(
            ["notifications.principal_phones", "notifications.principal_phone"]
        )
    elif "principal_phone" in payload.model_fields_set:
        norm_principal = _normalize_optional_phone(payload.principal_phone, "principal_phone")
        await settings_repository.upsert_setting(
            db,
            key="notifications.principal_phone",
            value=norm_principal or "",
            updated_by=actor.id,
            change_note="Updated via HOD directory",
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.principal_phones",
            value=[norm_principal] if norm_principal else [],
            updated_by=actor.id,
            change_note="Synced from principal_phone via HOD directory",
        )
        setting_keys_updated.extend(
            ["notifications.principal_phone", "notifications.principal_phones"]
        )

    if "management_phones" in payload.model_fields_set and payload.management_phones is not None:
        norm_mgmt = _normalize_phone_list_payload(
            payload.management_phones, "management_phones"
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.management_phones",
            value=norm_mgmt,
            updated_by=actor.id,
            change_note="Updated via HOD directory",
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.admin_office_phone",
            value=norm_mgmt[0] if norm_mgmt else "",
            updated_by=actor.id,
            change_note="Synced from management_phones via HOD directory",
        )
        setting_keys_updated.extend(
            ["notifications.management_phones", "notifications.admin_office_phone"]
        )
    elif "admin_office_phone" in payload.model_fields_set:
        norm_admin = _normalize_optional_phone(payload.admin_office_phone, "admin_office_phone")
        await settings_repository.upsert_setting(
            db,
            key="notifications.admin_office_phone",
            value=norm_admin or "",
            updated_by=actor.id,
            change_note="Updated via HOD directory",
        )
        await settings_repository.upsert_setting(
            db,
            key="notifications.management_phones",
            value=[norm_admin] if norm_admin else [],
            updated_by=actor.id,
            change_note="Synced from admin_office_phone via HOD directory",
        )
        setting_keys_updated.extend(
            ["notifications.admin_office_phone", "notifications.management_phones"]
        )

    dept_row = await settings_repository.get_setting_row(db, "notifications.department_hods")
    dept_map: dict[str, dict[str, str]] = (
        dict(dept_row.value) if dept_row is not None and isinstance(dept_row.value, dict) else {}
    )
    dept_map_changed = False
    explicit_venue_ids = {item.venue_id for item in payload.venues}
    explicit_dept_codes: set[str] = set()

    if payload.department_hods:
        active_venues = list(
            (await db.execute(select(Venue).where(Venue.archived_at.is_(None)))).scalars().all()
        )
        for dept_item in payload.department_hods:
            dept_code = dept_item.department_code.strip().upper()
            if not dept_code:
                raise AppError(
                    ErrorCode.VALIDATION_ERROR,
                    "department_code cannot be blank.",
                    status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                )
            explicit_dept_codes.add(dept_code)
            existing_entry = (
                dict(dept_map.get(dept_code) or {})
                if isinstance(dept_map.get(dept_code), dict)
                else {}
            )
            default_label = dict(CANONICAL_DEPARTMENT_HODS).get(dept_code, f"{dept_code} HOD")
            label = (
                (dept_item.label or "").strip()
                if "label" in dept_item.model_fields_set
                else str(existing_entry.get("label") or default_label)
            ) or default_label
            hod_name = (
                (dept_item.hod_name or "").strip()
                if "hod_name" in dept_item.model_fields_set
                else str(existing_entry.get("hod_name") or existing_entry.get("name") or "")
            )
            hod_phone = (
                _normalize_optional_phone(
                    dept_item.hod_phone, f"department_hods[{dept_code}].hod_phone"
                )
                or ""
                if "hod_phone" in dept_item.model_fields_set
                else str(existing_entry.get("hod_phone") or existing_entry.get("phone") or "")
            )
            hod_email = (
                (dept_item.hod_email or "").strip()
                if "hod_email" in dept_item.model_fields_set
                else str(existing_entry.get("hod_email") or existing_entry.get("email") or "")
            )

            dept_map[dept_code] = {
                "department_code": dept_code,
                "label": label,
                "hod_name": hod_name,
                "hod_phone": hod_phone,
                "hod_email": hod_email,
            }
            dept_map_changed = True

            for v in active_venues:
                if v.id in explicit_venue_ids:
                    continue
                cls = classify_venue_sms_scope(v)
                if cls.is_dept_seminar and dept_code in cls.department_codes:
                    if not v.department_code:
                        v.department_code = dept_code
                    v.hod_name = hod_name or None
                    v.hod_phone = hod_phone or None
                    v.hod_email = hod_email or None
                    await _sync_venue_hod_content_blocks(db, v)
                    venue_cache_keys.append(f"venue:{v.slug}")

    updated_venue_ids: list[str] = []
    for item in payload.venues:
        venue = (
            await db.execute(
                select(Venue).where(Venue.id == item.venue_id, Venue.archived_at.is_(None))
            )
        ).scalar_one_or_none()
        if venue is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                f"Venue '{item.venue_id}' not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )

        if "department_code" in item.model_fields_set:
            venue.department_code = (item.department_code or "").strip() or None
        if "hod_name" in item.model_fields_set:
            venue.hod_name = (item.hod_name or "").strip() or None
        if "hod_phone" in item.model_fields_set:
            venue.hod_phone = _normalize_optional_phone(
                item.hod_phone, f"venues[{venue.slug}].hod_phone"
            )
        if "hod_email" in item.model_fields_set:
            venue.hod_email = (item.hod_email or "").strip() or None

        await _sync_venue_hod_content_blocks(db, venue)

        cls = classify_venue_sms_scope(venue)
        if cls.is_dept_seminar and cls.department_codes:
            sync_code = (venue.department_code or cls.department_codes[0]).strip().upper()
            if sync_code and sync_code not in explicit_dept_codes:
                dept_map[sync_code] = {
                    "department_code": sync_code,
                    "label": dict(CANONICAL_DEPARTMENT_HODS).get(sync_code, f"{sync_code} HOD"),
                    "hod_name": venue.hod_name or "",
                    "hod_phone": venue.hod_phone or "",
                    "hod_email": venue.hod_email or "",
                }
                dept_map_changed = True

        venue_cache_keys.append(f"venue:{venue.slug}")
        updated_venue_ids.append(str(venue.id))

    if dept_map_changed:
        await settings_repository.upsert_setting(
            db,
            key="notifications.department_hods",
            value=dept_map,
            updated_by=actor.id,
            change_note="Updated department HODs via HOD directory",
        )
        setting_keys_updated.append("notifications.department_hods")

    await audit_service.log(
        db,
        actor,
        "notifications.hod_directory_update",
        "hod_directory",
        actor.id,
        after={
            "updated_venue_ids": updated_venue_ids,
            "updated_dept_codes": sorted(explicit_dept_codes),
            "setting_keys_updated": setting_keys_updated,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()

    for key in set(setting_keys_updated):
        await settings_service.invalidate_setting_cache(redis, key)
    if venue_cache_keys:
        await invalidate_caches(
            redis,
            exact_keys=["venues:list", *set(venue_cache_keys)],
            prefixes=["venues:list:"],
        )

    return await get_hod_directory(db, redis, settings)
