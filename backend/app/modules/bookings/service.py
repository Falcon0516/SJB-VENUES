"""Booking creation, idempotency, lifecycle transitions, cancel/reschedule, passes, and priority overrides."""

import asyncio
import base64
import binascii
import hashlib
import hmac
import json
import secrets
import uuid
from datetime import datetime, timedelta
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.enums import (
    SLOT_BLOCKING_BOOKING_STATUSES,
    BlockReason,
    BookingEventType,
    BookingMode,
    BookingStatus,
    CallbackStatus,
    DepositStatus,
    ErrorCode,
    NotificationEvent,
    RenterCategory,
    RenterType,
    StaffRoleName,
)
from app.core.errors import AppError
from app.core.events import DomainEvent, event_bus
from app.core.idempotency import IdempotencyStore, compute_request_hash
from app.core.models.auth import User
from app.core.models.bookings import Approval, Block, Booking, BookingAddon, BookingEvent
from app.core.models.content import CallbackRequest, Document
from app.core.models.payments import Deposit
from app.core.models.venues import ApprovalPolicy, Venue
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.redis import get_redis_client
from app.core.time import build_pg_tstzrange, ensure_utc, utc_now
from app.modules.approvals import escalation, policy_engine
from app.modules.approvals import repository as approvals_repo
from app.modules.audit import service as audit_service
from app.modules.availability import repository as avail_repo
from app.modules.availability import service as avail_service
from app.modules.bookings import pricing_bridge, repository
from app.modules.bookings.schemas import (
    AffectedBookingRead,
    BookingAddonRead,
    BookingCancelRequest,
    BookingCancelResponse,
    BookingCreateRequest,
    BookingOverrideRequest,
    BookingPassRead,
    BookingRescheduleRequest,
    BookingRescheduleResponse,
    BookingSubmitRequest,
    BookingTimelineEventRead,
    BookingUpdateRequest,
    CallbackRequestCreate,
    CallbackRequestRead,
    CancelPreviewResponse,
    InternalBookingCreateRequest,
    PassVerifyResponse,
    PriorityReservationCreateRequest,
    PriorityReservationResponse,
    RenterBookingDetailRead,
    RenterBookingSummaryRead,
)
from app.modules.bookings.state_machine import (
    BookingTrigger,
    TransitionContext,
    assert_transition,
    event_type_for_transition,
)
from app.modules.rbac.deps import StaffContext
from app.modules.settings import service as settings_service

PRIORITY_UNDO_PREFIX = "priority:undo:"
PRIORITY_UNDO_SECONDS = 30
SLOT_BLOCKING_VALUES = {s.value for s in SLOT_BLOCKING_BOOKING_STATUSES}


def _is_exclusion_violation(exc: IntegrityError) -> bool:
    orig = getattr(exc, "orig", None)
    pgcode = getattr(orig, "pgcode", None) or getattr(orig, "sqlstate", None)
    if pgcode == "23P01":
        return True
    msg = str(exc).lower()
    return "bookings_no_overlap" in msg or "blocks_no_overlap" in msg or "exclusion" in msg


async def _raise_slot_unavailable_with_alternatives(
    db: AsyncSession,
    redis: Redis,
    *,
    venue_id: uuid.UUID,
    desired_start: datetime,
    desired_end: datetime,
    exclude_booking_id: uuid.UUID | None = None,
    actor_user_id: uuid.UUID | None = None,
    message: str = "Requested time slot overlaps an existing booking.",
    cause: Exception | None = None,
) -> None:
    await db.rollback()
    fresh_venue = await avail_repo.get_venue(db, venue_id, include_hidden=True)
    alternatives = (
        await avail_service.find_nearest_free_alternatives(
            db,
            redis,
            venue=fresh_venue,
            desired_start=desired_start,
            desired_end=desired_end,
            exclude_booking_id=exclude_booking_id,
            actor_user_id=actor_user_id,
        )
        if fresh_venue is not None
        else []
    )
    raise AppError(
        ErrorCode.SLOT_UNAVAILABLE,
        message,
        details={"alternatives": [a.model_dump(mode="json") for a in alternatives]},
        status_code=status.HTTP_409_CONFLICT,
    ) from cause


async def _resolve_policy_and_escalation(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    renter_type: str,
    attendees: int,
    starts_at: datetime,
    ends_at: datetime,
    total_paise: int,
    addons_total_paise: int,
    event_details: dict[str, Any],
    is_instant: bool,
) -> tuple[bool, list[dict[str, Any]], dict[str, Any] | None]:
    if is_instant:
        return False, [], None

    rules = await approvals_repo.list_escalation_rules(db, include_inactive=False)
    specs = [
        escalation.EscalationRuleSpec(
            id=str(r.id),
            name=r.name,
            match=r.match,
            conditions=tuple(r.conditions or []),
            effect=dict(r.effect or {}),
            priority=r.priority,
            is_active=r.is_active,
        )
        for r in rules
    ]
    ctx = escalation.build_escalation_context(
        venue_id=venue.id,
        venue_name=venue.name,
        venue_tags=list(venue.tags or []),
        renter_type=renter_type,
        attendees=attendees,
        starts_at=starts_at,
        ends_at=ends_at,
        total_paise=total_paise,
        addons_total_paise=addons_total_paise,
        event_type=str(event_details.get("event_type") or event_details.get("category") or "")
        or None,
    )
    ev = escalation.evaluate_escalation_rules(specs, ctx)

    chosen_policy: ApprovalPolicy | None = None
    if ev.forced_policy_id is not None:
        chosen_policy = await approvals_repo.get_approval_policy(db, ev.forced_policy_id)
    if chosen_policy is None and venue.approval_policy_id is not None:
        chosen_policy = await approvals_repo.get_approval_policy(db, venue.approval_policy_id)
    if chosen_policy is None:
        default_id_raw = await settings_service.get_setting_value(
            db, redis, "booking.default_approval_policy_id"
        )
        if default_id_raw:
            try:
                chosen_policy = await approvals_repo.get_approval_policy(
                    db, uuid.UUID(str(default_id_raw))
                )
            except ValueError:
                chosen_policy = None
    if chosen_policy is None:
        chosen_policy = await approvals_repo.get_default_approval_policy(db)

    steps = (
        list(chosen_policy.steps)
        if chosen_policy and chosen_policy.steps
        else [
            {"order": 1, "role": StaffRoleName.PRINCIPAL.value},
        ]
    )
    assigned_to_role = StaffRoleName.PRINCIPAL.value if ev.needs_principal else None
    policy_snapshot: dict[str, Any] = {
        "policy_id": str(chosen_policy.id) if chosen_policy else None,
        "name": chosen_policy.name if chosen_policy else "Standard (either can approve)",
        "mode": chosen_policy.mode if chosen_policy else "any_one",
        "steps": steps,
        "reject_by_any": chosen_policy.reject_by_any if chosen_policy else True,
        "sla_hours": chosen_policy.sla_hours if chosen_policy else 48,
        "auto_expire_hours": chosen_policy.auto_expire_hours if chosen_policy else 120,
        "payment_deadline_hours": chosen_policy.payment_deadline_hours if chosen_policy else 24,
        "block_admin_only": ev.block_admin_only,
        "assigned_to_role": assigned_to_role,
    }
    matches_payload = [
        {
            "rule_id": m.rule_id,
            "rule_name": m.rule_name,
            "priority": m.priority,
            "effect": m.effect,
            "explanation": m.explanation,
        }
        for m in ev.matches
    ]
    return ev.needs_principal, matches_payload, policy_snapshot


def _create_approval_rows_for_snapshot(
    db: AsyncSession, booking_id: uuid.UUID, policy_snapshot: dict[str, Any] | None
) -> None:
    if not policy_snapshot:
        return
    for step in policy_snapshot.get("steps", []):
        db.add(
            Approval(
                booking_id=booking_id,
                step_order=int(step.get("order", 1)),
                required_role=str(step.get("role", StaffRoleName.PRINCIPAL.value)),
                version=1,
            )
        )


async def _attach_documents_to_booking(
    db: AsyncSession,
    *,
    booking_id: uuid.UUID,
    user_id: uuid.UUID,
    document_ids: list[uuid.UUID],
) -> None:
    if not document_ids:
        return
    docs = list(
        (
            await db.execute(
                select(Document).where(
                    Document.id.in_(document_ids),
                    Document.user_id == user_id,
                )
            )
        )
        .scalars()
        .all()
    )
    for doc in docs:
        doc.booking_id = booking_id


async def _build_renter_booking_detail(
    db: AsyncSession, booking_id: uuid.UUID, *, settings: Settings | None = None
) -> RenterBookingDetailRead:
    cfg = settings or get_settings()
    parts = await repository.get_booking_detail_parts(db, booking_id)
    if parts is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    booking, venue, user, addons, events, deposit, invoice, approvals = parts

    approval_summary: str | None = None
    if booking.approval_policy_snapshot:
        records = [
            policy_engine.ApprovalStepRecord(
                id=a.id,
                step_order=a.step_order,
                required_role=a.required_role,
                decided_by=a.decided_by,
                role=a.role,
                decision=a.decision,
                reason=a.reason,
                decided_at=a.decided_at,
            )
            for a in approvals
        ]
        prog = policy_engine.evaluate_progress(booking.approval_policy_snapshot, records)
        approval_summary = prog.summary_text

    qr_token: str | None = None
    if booking.status in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}:
        qr_token = sign_booking_pass_token(booking)

    return RenterBookingDetailRead(
        id=booking.id,
        reference=booking.reference,
        venue_id=booking.venue_id,
        venue_name=venue.name,
        venue_slug=venue.slug,
        venue_location=venue.location_text,
        booking_mode=venue.booking_mode,
        renter_type=booking.renter_type,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        buffer_minutes=booking.buffer_minutes,
        status=booking.status,
        version=booking.version,
        total_paise=booking.total_paise,
        price_snapshot=booking.price_snapshot,
        event_details=booking.event_details,
        attendees=booking.attendees,
        addons=[
            BookingAddonRead(
                addon_id=a.addon_id,
                name=a.addon_name_snapshot,
                unit=a.unit,
                qty=a.qty,
                unit_price_paise=a.unit_price_paise,
                total_paise=a.total_paise,
            )
            for a in addons
        ],
        conditions=[str(c) for c in (booking.conditions or [])],
        conditions_acknowledged_at=booking.conditions_acknowledged_at,
        callback_requested=booking.callback_requested,
        reschedule_count=booking.reschedule_count,
        hold_expires_at=booking.hold_expires_at,
        payment_deadline=booking.payment_deadline,
        submitted_at=booking.submitted_at,
        confirmed_at=booking.confirmed_at,
        cancelled_at=booking.cancelled_at,
        cancellation_reason=booking.cancellation_reason,
        deposit={
            "amount_paise": deposit.amount_paise,
            "status": deposit.status,
            "released_amount_paise": deposit.released_amount_paise,
            "deductions": deposit.deductions,
        }
        if deposit
        else None,
        invoice_url=(
            f"{cfg.public_base_url.rstrip('/')}{cfg.api_prefix}/bookings/{booking.id}/invoice/pdf"
            if invoice is not None
            else None
        ),
        qr_token=qr_token,
        approval_summary=approval_summary,
        timeline=[
            BookingTimelineEventRead(
                id=e.id,
                type=e.type,
                from_status=e.from_status,
                to_status=e.to_status,
                note=None
                if e.type in {BookingEventType.NOTE_ADDED.value, BookingEventType.CALL_LOGGED.value}
                else e.note,
                metadata=e.metadata_json,
                created_at=e.created_at,
            )
            for e in events
            if e.type not in {BookingEventType.NOTE_ADDED.value, BookingEventType.CALL_LOGGED.value}
        ],
        created_at=booking.created_at,
    )


async def create_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    user: User,
    payload: BookingCreateRequest,
    idempotency_key: str,
    ip: str | None = None,
    request_id: str | None = None,
) -> tuple[dict[str, Any], int]:
    """Create a booking (draft or submitted) with Idempotency-Key and DB exclusion constraint."""
    idem_store = IdempotencyStore(redis)
    actor_scope = f"user:{user.id}"
    route_path = "/api/v1/bookings"
    req_hash = compute_request_hash(
        "POST", route_path, actor_scope, payload.model_dump(mode="json")
    )

    hit = await idem_store.lookup(
        actor_scope=actor_scope, path=route_path, key=idempotency_key, request_hash=req_hash
    )
    if hit is not None:
        return dict(hit.response_body), hit.status_code

    acquired = await idem_store.acquire_lock(
        actor_scope=actor_scope, path=route_path, key=idempotency_key
    )
    if not acquired:
        for _ in range(20):
            await asyncio.sleep(0.1)
            hit = await idem_store.lookup(
                actor_scope=actor_scope,
                path=route_path,
                key=idempotency_key,
                request_hash=req_hash,
            )
            if hit is not None:
                return dict(hit.response_body), hit.status_code
        raise AppError(
            ErrorCode.CONFLICT,
            "Booking request with this Idempotency-Key is already in progress.",
            status_code=status.HTTP_409_CONFLICT,
        )

    try:
        maintenance_mode = bool(
            await settings_service.get_setting_value(db, redis, "flags.maintenance_mode")
        )
        if maintenance_mode:
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Booking submissions are temporarily paused during maintenance.",
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        venue = await avail_repo.get_venue(db, payload.venue_id, include_hidden=False)
        if venue is None:
            raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

        starts_utc = ensure_utc(payload.starts_at)
        ends_utc = ensure_utc(payload.ends_at)
        renter_type = user.renter_type or RenterType.EXTERNAL_INDIVIDUAL.value

        if not payload.save_as_draft:
            buffer_minutes = await avail_service.validate_booking_slot(
                db,
                redis,
                venue=venue,
                starts_at=starts_utc,
                ends_at=ends_utc,
                attendees=payload.attendees,
                actor_user_id=user.id,
                enforce_lead_and_window=True,
                enforce_holds=True,
            )
        else:
            buffer_minutes = venue.buffer_minutes

        quote = await pricing_bridge.calculate_quote_and_lock_addons(
            db,
            redis,
            venue=venue,
            renter_type=renter_type,
            user=user,
            starts_at=starts_utc,
            ends_at=ends_utc,
            addons_req=[
                pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty)
                for a in payload.addons
            ],
            lock_and_decrement_stock=not payload.save_as_draft,
            expected_quote_hash=payload.quote_hash,
        )

        now = utc_now()
        instant_enabled = bool(
            await settings_service.get_setting_value(db, redis, "flags.instant_booking_enabled")
        )
        is_instant = venue.booking_mode == BookingMode.INSTANT.value and instant_enabled

        needs_principal: bool = False
        escalation_matches: list[dict[str, Any]] = []
        policy_snapshot: dict[str, Any] | None = None
        if payload.save_as_draft:
            target_status = BookingStatus.DRAFT
            hold_expires_at = None
            submitted_at = None
            event_details_payload = dict(payload.event_details)
        else:
            event_details_payload = await pricing_bridge.enrich_event_details_with_ai_summary(
                db,
                redis,
                adapters,
                event_details={**payload.event_details, "stock_committed": True},
                venue_name=venue.name,
                attendees=payload.attendees,
                user_id=user.id,
            )
            target_status = (
                BookingStatus.PAYMENT_PENDING if is_instant else BookingStatus.REQUESTED
            )
            assert_transition(
                TransitionContext(
                    from_status=BookingStatus.DRAFT,
                    to_status=target_status,
                    actor="renter",
                    trigger=BookingTrigger.SUBMIT,
                    booking_mode=BookingMode.INSTANT if is_instant else BookingMode.REQUEST,
                )
            )
            hold_minutes = int(
                await settings_service.get_setting_value(db, redis, "booking.hold_minutes")
            )
            hold_expires_at = (
                now + timedelta(minutes=hold_minutes) if is_instant else None
            )
            submitted_at = now if not is_instant else None
            needs_principal, escalation_matches, policy_snapshot = (
                await _resolve_policy_and_escalation(
                    db,
                    redis,
                    venue=venue,
                    renter_type=renter_type,
                    attendees=payload.attendees,
                    starts_at=starts_utc,
                    ends_at=ends_utc,
                    total_paise=quote.total_paise,
                    addons_total_paise=quote.addons_total_paise,
                    event_details=payload.event_details,
                    is_instant=is_instant,
                )
            )

        booking = Booking(
            user_id=user.id,
            venue_id=venue.id,
            renter_type=renter_type,
            starts_at=starts_utc,
            ends_at=ends_utc,
            buffer_minutes=buffer_minutes,
            status=target_status.value,
            version=1,
            price_snapshot=quote.snapshot,
            total_paise=quote.total_paise,
            event_details=event_details_payload,
            attendees=payload.attendees,
            approval_policy_snapshot=policy_snapshot,
            escalation_matches=escalation_matches,
            needs_principal=needs_principal,
            hold_expires_at=hold_expires_at,
            submitted_at=submitted_at,
        )

        venue_id_val = venue.id
        user_id_val = user.id

        try:
            async with db.begin_nested():
                db.add(booking)
                await db.flush()
        except IntegrityError as exc:
            if _is_exclusion_violation(exc):
                await _raise_slot_unavailable_with_alternatives(
                    db,
                    redis,
                    venue_id=venue_id_val,
                    desired_start=starts_utc,
                    desired_end=ends_utc,
                    actor_user_id=user_id_val,
                    cause=exc,
                )
            await db.rollback()
            raise

        for line in quote.addon_lines:
            db.add(
                BookingAddon(
                    booking_id=booking.id,
                    addon_id=uuid.UUID(str(line["addon_id"])),
                    addon_name_snapshot=str(line["addon_name_snapshot"]),
                    unit=str(line["unit"]),
                    qty=int(line["qty"]),
                    unit_price_paise=int(line["unit_price_paise"]),
                    total_paise=int(line["total_paise"]),
                )
            )

        await _attach_documents_to_booking(
            db, booking_id=booking.id, user_id=user.id, document_ids=payload.document_ids
        )

        if not payload.save_as_draft:
            if not is_instant:
                _create_approval_rows_for_snapshot(db, booking.id, policy_snapshot)
            if quote.deposit_paise > 0:
                db.add(
                    Deposit(
                        booking_id=booking.id,
                        amount_paise=quote.deposit_paise,
                        status=DepositStatus.HELD.value,
                    )
                )

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=user.id,
                type=BookingEventType.CREATED.value,
                to_status=BookingStatus.DRAFT.value,
                note="Booking created.",
            )
        )
        if not payload.save_as_draft:
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=user.id,
                    type=BookingEventType.SUBMITTED.value,
                    from_status=BookingStatus.DRAFT.value,
                    to_status=target_status.value,
                    note="Submitted for approval." if not is_instant else "Instant checkout hold created.",
                )
            )

        await audit_service.log(
            db,
            user,
            "booking.create",
            "booking",
            booking.id,
            after={
                "reference": booking.reference,
                "venue_id": str(venue.id),
                "status": booking.status,
                "total_paise": booking.total_paise,
            },
            ip=ip,
            request_id=request_id,
        )

        if not payload.save_as_draft:
            await pricing_bridge.enqueue_booking_notification(
                db,
                adapters,
                redis,
                user_id=user.id,
                booking_id=booking.id,
                event=NotificationEvent.BOOKING_REQUESTED,
                recipient_email=user.email,
                recipient_phone=user.phone,
                subject=f"Booking {booking.reference} received",
                body=f"Your booking request {booking.reference} for {venue.name} has been received.",
            )
            if not is_instant:
                await pricing_bridge.enqueue_booking_notification(
                    db,
                    adapters,
                    redis,
                    user_id=None,
                    booking_id=booking.id,
                    event=NotificationEvent.REQUEST_RECEIVED_STAFF,
                    recipient_email="principal@sjbit.edu.in",
                    subject=f"New booking request {booking.reference} ({venue.name})",
                    body=f"{user.name} requested {venue.name} ({booking.reference}).",
                    context={"skip_escalation_sms": True},
                )
            await pricing_bridge.dispatch_hod_alert_for_booking(
                db,
                adapters,
                redis,
                booking=booking,
                venue=venue,
                renter=user,
                event=NotificationEvent.BOOKING_REQUESTED,
                status_label="Instant Hold Created" if is_instant else "New Request",
            )

        try:
            await db.commit()
        except IntegrityError as exc:
            if _is_exclusion_violation(exc):
                await _raise_slot_unavailable_with_alternatives(
                    db,
                    redis,
                    venue_id=venue_id_val,
                    desired_start=starts_utc,
                    desired_end=ends_utc,
                    actor_user_id=user_id_val,
                    cause=exc,
                )
            await db.rollback()
            raise

        if not payload.save_as_draft:
            await avail_service.consume_user_overlapping_holds(
                redis,
                venue_id=venue.id,
                user_id=user.id,
                starts_at=starts_utc,
                ends_at=ends_utc,
                buffer_minutes=buffer_minutes,
            )

        detail = await _build_renter_booking_detail(db, booking.id)
        detail_payload = detail.model_dump(mode="json")
        await idem_store.store(
            actor_scope=actor_scope,
            path=route_path,
            key=idempotency_key,
            request_hash=req_hash,
            status_code=status.HTTP_201_CREATED,
            response_body=detail_payload,
        )
        await event_bus.publish(
            DomainEvent(
                name="booking.created",
                payload={
                    "booking_id": str(booking.id),
                    "reference": booking.reference,
                    "venue_id": str(venue.id),
                    "status": booking.status,
                    "needs_principal": booking.needs_principal,
                },
                actor_id=user.id,
                publish_realtime=True,
            )
        )
        return detail_payload, status.HTTP_201_CREATED
    finally:
        await idem_store.release_lock(
            actor_scope=actor_scope, path=route_path, key=idempotency_key
        )


async def list_my_bookings(
    db: AsyncSession,
    *,
    user: User,
    tab: str | None,
    status_filter: str | None,
    cursor: str | None,
    limit: int,
) -> CursorPage[RenterBookingSummaryRead]:
    decoded = decode_cursor(cursor)
    offset = int(decoded.get("offset", 0)) if decoded else 0
    rows = await repository.list_renter_bookings(
        db,
        user_id=user.id,
        tab=tab,
        status_filter=status_filter,
        offset=offset,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor = encode_cursor({"offset": offset + limit}) if has_more else None
    items = [
        RenterBookingSummaryRead(
            id=b.id,
            reference=b.reference,
            venue_id=b.venue_id,
            venue_name=venue_name,
            venue_slug=venue_slug,
            starts_at=b.starts_at,
            ends_at=b.ends_at,
            status=b.status,
            version=b.version,
            total_paise=b.total_paise,
            attendees=b.attendees,
            needs_principal=b.needs_principal,
            event_title=(b.event_details or {}).get("title"),
            hold_expires_at=b.hold_expires_at,
            payment_deadline=b.payment_deadline,
            created_at=b.created_at,
        )
        for b, venue_name, venue_slug in page_rows
    ]
    return CursorPage[RenterBookingSummaryRead](items=items, next_cursor=next_cursor)


async def get_my_booking_detail(
    db: AsyncSession,
    *,
    user: User,
    booking_id: uuid.UUID,
    settings: Settings | None = None,
) -> RenterBookingDetailRead:
    booking = await repository.get_booking_by_id(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    return await _build_renter_booking_detail(db, booking.id, settings=settings)


async def update_booking(
    db: AsyncSession,
    redis: Redis,
    *,
    user: User,
    booking_id: uuid.UUID,
    payload: BookingUpdateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> RenterBookingDetailRead:
    """Allow renter edits only in `draft` or `needs_changes` statuses."""
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    if booking.status not in {BookingStatus.DRAFT.value, BookingStatus.NEEDS_CHANGES.value}:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Bookings can only be edited in 'draft' or 'needs_changes' status (current: '{booking.status}').",
            status_code=status.HTTP_409_CONFLICT,
        )
    if payload.expected_version is not None and booking.version != payload.expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": payload.expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

    new_start = ensure_utc(payload.starts_at) if payload.starts_at else ensure_utc(booking.starts_at)
    new_end = ensure_utc(payload.ends_at) if payload.ends_at else ensure_utc(booking.ends_at)
    new_attendees = payload.attendees if payload.attendees is not None else booking.attendees
    new_details = payload.event_details if payload.event_details is not None else booking.event_details

    existing_addons = list(
        (await db.execute(select(BookingAddon).where(BookingAddon.booking_id == booking.id)))
        .scalars()
        .all()
    )
    addons_req = (
        [pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty) for a in payload.addons]
        if payload.addons is not None
        else [pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty) for a in existing_addons]
    )

    is_blocking = booking.status in SLOT_BLOCKING_VALUES
    if is_blocking:
        await avail_service.validate_booking_slot(
            db,
            redis,
            venue=venue,
            starts_at=new_start,
            ends_at=new_end,
            attendees=new_attendees,
            exclude_booking_id=booking.id,
            actor_user_id=user.id,
            enforce_lead_and_window=True,
            enforce_holds=False,
        )
        if payload.addons is not None:
            await pricing_bridge.restock_booking_addons(db, booking.id)

    quote = await pricing_bridge.calculate_quote_and_lock_addons(
        db,
        redis,
        venue=venue,
        renter_type=booking.renter_type,
        user=user,
        starts_at=new_start,
        ends_at=new_end,
        addons_req=addons_req,
        lock_and_decrement_stock=bool(is_blocking and payload.addons is not None),
    )

    booking.starts_at = new_start
    booking.ends_at = new_end
    booking.attendees = new_attendees
    booking.event_details = new_details
    booking.price_snapshot = quote.snapshot
    booking.total_paise = quote.total_paise
    booking.version += 1

    if payload.addons is not None:
        await db.execute(delete(BookingAddon).where(BookingAddon.booking_id == booking.id))
        for line in quote.addon_lines:
            db.add(
                BookingAddon(
                    booking_id=booking.id,
                    addon_id=uuid.UUID(str(line["addon_id"])),
                    addon_name_snapshot=str(line["addon_name_snapshot"]),
                    unit=str(line["unit"]),
                    qty=int(line["qty"]),
                    unit_price_paise=int(line["unit_price_paise"]),
                    total_paise=int(line["total_paise"]),
                )
            )

    if payload.document_ids:
        await _attach_documents_to_booking(
            db, booking_id=booking.id, user_id=user.id, document_ids=payload.document_ids
        )

    dep = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    if dep is not None:
        dep.amount_paise = quote.deposit_paise
    elif is_blocking and quote.deposit_paise > 0:
        db.add(Deposit(booking_id=booking.id, amount_paise=quote.deposit_paise, status=DepositStatus.HELD.value))

    upd_venue_id = venue.id
    upd_booking_id = booking.id
    try:
        async with db.begin_nested():
            await db.flush()
    except IntegrityError as exc:
        if _is_exclusion_violation(exc):
            await _raise_slot_unavailable_with_alternatives(
                db,
                redis,
                venue_id=upd_venue_id,
                desired_start=new_start,
                desired_end=new_end,
                exclude_booking_id=upd_booking_id,
                message="Updated time slot overlaps another booking.",
                cause=exc,
            )
        await db.rollback()
        raise

    await audit_service.log(
        db,
        user,
        "booking.update",
        "booking",
        booking.id,
        after={"version": booking.version, "total_paise": booking.total_paise},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return await _build_renter_booking_detail(db, booking.id)


async def submit_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    user: User,
    booking_id: uuid.UUID,
    payload: BookingSubmitRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> RenterBookingDetailRead:
    """Submit a `draft` booking or resubmit a `needs_changes` booking (preserving approvals history)."""
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    if payload.expected_version is not None and booking.version != payload.expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": payload.expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=False)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

    from_status = BookingStatus(booking.status)
    instant_enabled = bool(
        await settings_service.get_setting_value(db, redis, "flags.instant_booking_enabled")
    )
    is_instant = venue.booking_mode == BookingMode.INSTANT.value and instant_enabled

    if from_status == BookingStatus.DRAFT:
        target_status = BookingStatus.PAYMENT_PENDING if is_instant else BookingStatus.REQUESTED
        trigger = BookingTrigger.SUBMIT
        booking_mode = BookingMode.INSTANT if is_instant else BookingMode.REQUEST
    elif from_status == BookingStatus.NEEDS_CHANGES:
        target_status = BookingStatus.REQUESTED
        trigger = BookingTrigger.RESUBMIT
        booking_mode = BookingMode.REQUEST
    else:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Cannot submit booking from '{from_status.value}' status.",
            status_code=status.HTTP_409_CONFLICT,
        )

    assert_transition(
        TransitionContext(
            from_status=from_status,
            to_status=target_status,
            actor="renter",
            trigger=trigger,
            booking_mode=booking_mode,
        )
    )

    buffer_minutes = await avail_service.validate_booking_slot(
        db,
        redis,
        venue=venue,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        attendees=booking.attendees,
        exclude_booking_id=booking.id,
        actor_user_id=user.id,
        enforce_lead_and_window=True,
        enforce_holds=from_status == BookingStatus.DRAFT,
    )

    existing_addons = list(
        (await db.execute(select(BookingAddon).where(BookingAddon.booking_id == booking.id)))
        .scalars()
        .all()
    )
    addons_req = [
        pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty)
        for a in existing_addons
    ]
    quote = await pricing_bridge.calculate_quote_and_lock_addons(
        db,
        redis,
        venue=venue,
        renter_type=booking.renter_type,
        user=user,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        addons_req=addons_req,
        lock_and_decrement_stock=from_status == BookingStatus.DRAFT,
        expected_quote_hash=payload.quote_hash,
    )

    now = utc_now()
    booking.buffer_minutes = buffer_minutes
    booking.price_snapshot = quote.snapshot
    booking.total_paise = quote.total_paise
    booking.status = target_status.value
    booking.version += 1

    if from_status == BookingStatus.DRAFT:
        booking.event_details = await pricing_bridge.enrich_event_details_with_ai_summary(
            db,
            redis,
            adapters,
            event_details={**(booking.event_details or {}), "stock_committed": True},
            venue_name=venue.name,
            attendees=booking.attendees,
            user_id=user.id,
            reference=booking.reference,
        )
        hold_minutes = int(
            await settings_service.get_setting_value(db, redis, "booking.hold_minutes")
        )
        booking.hold_expires_at = now + timedelta(minutes=hold_minutes) if is_instant else None
        booking.submitted_at = now if not is_instant else None
        needs_principal, escalation_matches, policy_snapshot = await _resolve_policy_and_escalation(
            db,
            redis,
            venue=venue,
            renter_type=booking.renter_type,
            attendees=booking.attendees,
            starts_at=booking.starts_at,
            ends_at=booking.ends_at,
            total_paise=quote.total_paise,
            addons_total_paise=quote.addons_total_paise,
            event_details=booking.event_details,
            is_instant=is_instant,
        )
        booking.needs_principal = needs_principal
        booking.escalation_matches = escalation_matches
        booking.approval_policy_snapshot = policy_snapshot
        if not is_instant:
            _create_approval_rows_for_snapshot(db, booking.id, policy_snapshot)
        if quote.deposit_paise > 0:
            db.add(
                Deposit(
                    booking_id=booking.id,
                    amount_paise=quote.deposit_paise,
                    status=DepositStatus.HELD.value,
                )
            )
    else:
        # Resubmission keeps prior approvals history and creates a fresh review round
        booking.event_details = await pricing_bridge.enrich_event_details_with_ai_summary(
            db,
            redis,
            adapters,
            event_details=booking.event_details,
            venue_name=venue.name,
            attendees=booking.attendees,
            user_id=user.id,
            reference=booking.reference,
        )
        booking.submitted_at = now
        snap = dict(booking.approval_policy_snapshot or {})
        needs_principal, escalation_matches, policy_snapshot = await _resolve_policy_and_escalation(
            db,
            redis,
            venue=venue,
            renter_type=booking.renter_type,
            attendees=booking.attendees,
            starts_at=booking.starts_at,
            ends_at=booking.ends_at,
            total_paise=quote.total_paise,
            addons_total_paise=quote.addons_total_paise,
            event_details=booking.event_details,
            is_instant=False,
        )
        booking.needs_principal = needs_principal
        booking.escalation_matches = escalation_matches
        booking.approval_policy_snapshot = policy_snapshot or snap

    sub_venue_id = venue.id
    sub_booking_id = booking.id
    sub_user_id = user.id
    sub_starts_at = ensure_utc(booking.starts_at)
    sub_ends_at = ensure_utc(booking.ends_at)
    try:
        async with db.begin_nested():
            await db.flush()
    except IntegrityError as exc:
        if _is_exclusion_violation(exc):
            await _raise_slot_unavailable_with_alternatives(
                db,
                redis,
                venue_id=sub_venue_id,
                desired_start=sub_starts_at,
                desired_end=sub_ends_at,
                exclude_booking_id=sub_booking_id,
                actor_user_id=sub_user_id,
                message="Requested time slot is no longer available.",
                cause=exc,
            )
        await db.rollback()
        raise

    ev_type = event_type_for_transition(from_status, target_status, trigger)
    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=user.id,
            type=ev_type.value,
            from_status=from_status.value,
            to_status=target_status.value,
            note="Resubmitted after renter updates."
            if from_status == BookingStatus.NEEDS_CHANGES
            else "Submitted.",
        )
    )
    if from_status == BookingStatus.NEEDS_CHANGES:
        await db.flush()
        # Ensure new round Approval rows have created_at >= RESUBMITTED event timestamp
        _create_approval_rows_for_snapshot(db, booking.id, booking.approval_policy_snapshot)

    await audit_service.log(
        db,
        user,
        "booking.submit",
        "booking",
        booking.id,
        before={"status": from_status.value},
        after={"status": booking.status, "version": booking.version},
        ip=ip,
        request_id=request_id,
    )
    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=user.id,
        booking_id=booking.id,
        event=NotificationEvent.BOOKING_REQUESTED,
        recipient_email=user.email,
        recipient_phone=user.phone,
        subject=f"Booking {booking.reference} submitted",
        body=f"Your booking {booking.reference} for {venue.name} has been submitted.",
    )
    if not is_instant:
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=None,
            booking_id=booking.id,
            event=NotificationEvent.REQUEST_RECEIVED_STAFF,
            recipient_email="principal@sjbit.edu.in",
            subject=f"Booking request {booking.reference} submitted ({venue.name})",
            body=f"{user.name} submitted {venue.name} ({booking.reference}).",
            context={"skip_escalation_sms": True},
        )
    await pricing_bridge.dispatch_hod_alert_for_booking(
        db,
        adapters,
        redis,
        booking=booking,
        venue=venue,
        renter=user,
        event=NotificationEvent.BOOKING_REQUESTED,
        status_label=(
            "Resubmitted"
            if from_status == BookingStatus.NEEDS_CHANGES
            else ("Instant Hold Created" if is_instant else "New Request")
        ),
    )
    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="booking.submitted",
            payload={"booking_id": str(booking.id), "status": booking.status},
            actor_id=user.id,
            publish_realtime=True,
        )
    )
    return await _build_renter_booking_detail(db, booking.id)


def compute_cancellation_refund_math(
    *,
    cancellation_cfg: dict[str, Any],
    hours_before_start: float,
    price_snapshot: dict[str, Any],
    paid_paise: int,
    already_refunded_paise: int,
    deposit_paise: int,
    initiated_by_staff: bool = False,
    is_priority_impacted: bool = False,
) -> tuple[int, int, int, int, int, int]:
    """Pure integer-paise cancellation refund calculation.

    Returns:
        (refund_percent, eligible_base_paise, non_refundable_fees_paise,
         fee_refund_paise, deposit_refund_paise, total_refund_paise)
    """
    if is_priority_impacted:
        refund_percent = int(cancellation_cfg.get("institute_priority_refund_percent", 100))
    elif initiated_by_staff:
        refund_percent = int(cancellation_cfg.get("staff_initiated_refund_percent", 100))
    else:
        tiers = list(cancellation_cfg.get("tiers", []))
        tiers.sort(key=lambda t: float(t.get("min_hours_before", 0)), reverse=True)
        refund_percent = 0
        for tier in tiers:
            if hours_before_start >= float(tier.get("min_hours_before", 0)):
                refund_percent = int(tier.get("refund_percent", 0))
                break

    if paid_paise <= 0:
        return refund_percent, 0, 0, 0, 0, 0

    non_refundable = int(cancellation_cfg.get("non_refundable_fees_paise", 0))
    applies_to = set(cancellation_cfg.get("applies_to", ["rental", "addons", "cleaning"]))

    has_component_breakdown = any(
        k in price_snapshot for k in ("rental_paise", "addons_total_paise", "cleaning_paise")
    )
    if has_component_breakdown:
        base_sum = 0
        if "rental" in applies_to:
            base_sum += max(
                0,
                int(price_snapshot.get("rental_paise", 0))
                + int(price_snapshot.get("surcharge_paise", 0))
                - int(price_snapshot.get("discount_paise", 0)),
            )
        if "addons" in applies_to:
            base_sum += int(price_snapshot.get("addons_total_paise", 0))
        if "cleaning" in applies_to:
            base_sum += int(price_snapshot.get("cleaning_paise", 0))
        taxable_sub = int(price_snapshot.get("taxable_subtotal_paise", base_sum))
        tax_total = int(price_snapshot.get("tax_paise", 0))
        if tax_total > 0 and taxable_sub > 0:
            tax_share = int(
                (Decimal(tax_total) * Decimal(base_sum) / Decimal(taxable_sub)).quantize(
                    Decimal("1"), rounding=ROUND_HALF_UP
                )
            )
        else:
            tax_share = 0
        eligible_base = max(0, base_sum + tax_share - non_refundable)
    else:
        eligible_base = max(0, paid_paise - deposit_paise - non_refundable)

    fee_refund = int(
        ((Decimal(eligible_base) * Decimal(refund_percent)) / Decimal(100)).quantize(
            Decimal("1"), rounding=ROUND_HALF_UP
        )
    )
    deposit_refund = max(0, min(deposit_paise, paid_paise - already_refunded_paise - fee_refund))
    remaining_refundable = max(0, paid_paise - already_refunded_paise)
    total_refund = min(remaining_refundable, fee_refund + deposit_refund)
    return (
        refund_percent,
        eligible_base,
        non_refundable,
        fee_refund,
        deposit_refund,
        total_refund,
    )


async def _effective_cancellation_config(
    db: AsyncSession, redis: Redis, venue: Venue
) -> dict[str, Any]:
    global_cfg = await settings_service.get_setting_value(db, redis, "cancellation.tiers")
    if venue.cancellation_override:
        merged = dict(global_cfg)
        merged.update(venue.cancellation_override)
        return merged
    return dict(global_cfg)


async def preview_cancellation(
    db: AsyncSession,
    redis: Redis,
    *,
    user: User,
    booking_id: uuid.UUID,
    initiated_by_staff: bool = False,
) -> CancelPreviewResponse:
    booking = await repository.get_booking_by_id(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if not initiated_by_staff and booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)

    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    assert venue is not None
    cfg = await _effective_cancellation_config(db, redis, venue)
    hours_before = (ensure_utc(booking.starts_at) - utc_now()).total_seconds() / 3600.0
    paid_paise, refunded_paise, _ = await pricing_bridge.get_booking_payment_totals(db, booking.id)
    dep = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    deposit_paise = int(dep.amount_paise) if dep else int((booking.price_snapshot or {}).get("deposit_paise", 0))
    is_priority_affected = (
        await db.execute(
            select(BookingEvent.id)
            .where(
                BookingEvent.booking_id == booking.id,
                BookingEvent.type == BookingEventType.PRIORITY_AFFECTED.value,
            )
            .limit(1)
        )
    ).scalar_one_or_none() is not None

    pct, eligible, non_ref, fee_ref, dep_ref, total_ref = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=hours_before,
        price_snapshot=booking.price_snapshot or {},
        paid_paise=paid_paise,
        already_refunded_paise=refunded_paise,
        deposit_paise=deposit_paise,
        initiated_by_staff=initiated_by_staff,
        is_priority_impacted=is_priority_affected,
    )
    return CancelPreviewResponse(
        booking_id=booking.id,
        reference=booking.reference,
        hours_before_start=round(hours_before, 2),
        refund_percent=pct,
        paid_paise=paid_paise,
        eligible_base_paise=eligible,
        non_refundable_fees_paise=non_ref,
        fee_refund_paise=fee_ref,
        deposit_refund_paise=dep_ref,
        total_refund_paise=total_ref,
    )


async def cancel_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    actor_user: User,
    booking_id: uuid.UUID,
    payload: BookingCancelRequest,
    initiated_by_staff: bool = False,
    staff: StaffContext | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> BookingCancelResponse:
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if initiated_by_staff:
        assert staff is not None
        staff.assert_venue_access(booking.venue_id)
    elif booking.user_id != actor_user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)

    if payload.expected_version is not None and booking.version != payload.expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": payload.expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    from_status = BookingStatus(booking.status)
    assert_transition(
        TransitionContext(
            from_status=from_status,
            to_status=BookingStatus.CANCELLED,
            actor="staff" if initiated_by_staff else "renter",
            trigger=BookingTrigger.CANCEL,
        )
    )

    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    assert venue is not None
    cfg = await _effective_cancellation_config(db, redis, venue)
    hours_before = (ensure_utc(booking.starts_at) - utc_now()).total_seconds() / 3600.0
    paid_paise, refunded_paise, _ = await pricing_bridge.get_booking_payment_totals(db, booking.id)
    dep = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    deposit_paise = int(dep.amount_paise) if dep else int((booking.price_snapshot or {}).get("deposit_paise", 0))
    is_priority_affected = (
        await db.execute(
            select(BookingEvent.id)
            .where(
                BookingEvent.booking_id == booking.id,
                BookingEvent.type == BookingEventType.PRIORITY_AFFECTED.value,
            )
            .limit(1)
        )
    ).scalar_one_or_none() is not None

    _pct, _elig, _non_ref, _fee_ref, dep_ref, total_ref = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=hours_before,
        price_snapshot=booking.price_snapshot or {},
        paid_paise=paid_paise,
        already_refunded_paise=refunded_paise,
        deposit_paise=deposit_paise,
        initiated_by_staff=initiated_by_staff,
        is_priority_impacted=is_priority_affected,
    )

    if from_status.value in SLOT_BLOCKING_VALUES:
        await pricing_bridge.restock_booking_addons(db, booking.id)

    now = utc_now()
    reason_text = (payload.reason or ("Cancelled by staff." if initiated_by_staff else "Cancelled by renter.")).strip()
    booking.status = BookingStatus.CANCELLED.value
    booking.cancelled_at = now
    booking.cancellation_reason = reason_text
    booking.version += 1

    refund_row = None
    if total_ref > 0:
        refund_row = await pricing_bridge.execute_refund(
            db,
            adapters,
            booking=booking,
            amount_paise=total_ref,
            reason=reason_text,
            initiated_by=actor_user.id,
            release_deposit=dep_ref > 0,
            redis=redis,
        )
        if refund_row is not None:
            already_logged_refund = any(
                isinstance(obj, BookingEvent)
                and obj.booking_id == booking.id
                and obj.type == BookingEventType.REFUND_ISSUED.value
                and (obj.metadata_json or {}).get("refund_id") == str(refund_row.id)
                for obj in db.new
            )
            if not already_logged_refund:
                db.add(
                    BookingEvent(
                        booking_id=booking.id,
                        actor_id=actor_user.id,
                        type=BookingEventType.REFUND_ISSUED.value,
                        note=f"Refund of {total_ref} paise initiated.",
                        metadata_json={"refund_id": str(refund_row.id), "amount_paise": total_ref},
                    )
                )
    elif dep is not None and dep.status == DepositStatus.HELD.value:
        dep.status = DepositStatus.RELEASED.value
        dep.released_amount_paise = 0
        dep.released_at = now

    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=actor_user.id,
            type=BookingEventType.CANCELLED.value,
            from_status=from_status.value,
            to_status=BookingStatus.CANCELLED.value,
            note=reason_text,
        )
    )
    await audit_service.log(
        db,
        actor_user,
        "booking.cancel",
        "booking",
        booking.id,
        before={"status": from_status.value},
        after={"status": booking.status, "refund_paise": total_ref, "reason": reason_text},
        ip=ip,
        request_id=request_id,
    )

    renter = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one()
    from app.core.money import format_inr

    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=renter.id,
        booking_id=booking.id,
        event=NotificationEvent.CANCELLED,
        recipient_email=renter.email,
        recipient_phone=renter.phone,
        subject=f"Booking {booking.reference} cancelled",
        body=f"Booking {booking.reference} has been cancelled. {reason_text}",
        context={
            "reason": reason_text,
            "refund_amount": format_inr(total_ref) if total_ref > 0 else "",
        },
    )
    if refund_row is not None:
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=NotificationEvent.REFUND_ISSUED,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Refund issued for {booking.reference}",
            body=f"A refund of ₹{total_ref / 100:.2f} has been initiated for {booking.reference}.",
            context={"reason": reason_text, "refund_amount": format_inr(total_ref)},
        )
    await pricing_bridge.dispatch_hod_alert_for_booking(
        db,
        adapters,
        redis,
        booking=booking,
        venue=venue,
        renter=renter,
        event=NotificationEvent.CANCELLED,
        status_label="Cancelled",
    )

    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="booking.cancelled",
            payload={"booking_id": str(booking.id), "reference": booking.reference, "refund_paise": total_ref},
            actor_id=actor_user.id,
            publish_realtime=True,
        )
    )
    return BookingCancelResponse(
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        version=booking.version,
        refund_paise=total_ref,
        deposit_refund_paise=dep_ref,
        refund_id=refund_row.id if refund_row else None,
    )


async def reschedule_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    user: User,
    booking_id: uuid.UUID,
    payload: BookingRescheduleRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> BookingRescheduleResponse:
    reschedule_flag = bool(
        await settings_service.get_setting_value(db, redis, "flags.reschedule_enabled")
    )
    if not reschedule_flag:
        raise AppError(
            ErrorCode.REFUND_NOT_ALLOWED,
            "Rescheduling is currently disabled.",
            status_code=status.HTTP_409_CONFLICT,
        )

    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    if payload.expected_version is not None and booking.version != payload.expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": payload.expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    if booking.status not in {
        BookingStatus.REQUESTED.value,
        BookingStatus.UNDER_REVIEW.value,
        BookingStatus.NEEDS_CHANGES.value,
        BookingStatus.APPROVED.value,
        BookingStatus.CONFIRMED.value,
    }:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Booking cannot be rescheduled in '{booking.status}' status.",
            status_code=status.HTTP_409_CONFLICT,
        )

    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=False)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

    cfg = await _effective_cancellation_config(db, redis, venue)
    resched_cfg = dict(cfg.get("reschedule", {}))
    if not resched_cfg.get("allowed", True):
        raise AppError(
            ErrorCode.REFUND_NOT_ALLOWED,
            "Rescheduling is not allowed for this venue.",
            status_code=status.HTTP_409_CONFLICT,
        )

    is_priority_affected = (
        await db.execute(
            select(BookingEvent.id)
            .where(
                BookingEvent.booking_id == booking.id,
                BookingEvent.type == BookingEventType.PRIORITY_AFFECTED.value,
            )
            .limit(1)
        )
    ).scalar_one_or_none() is not None

    max_times = int(resched_cfg.get("max_times", 1))
    if not is_priority_affected and booking.reschedule_count >= max_times:
        raise AppError(
            ErrorCode.REFUND_NOT_ALLOWED,
            f"Maximum reschedule limit ({max_times}) reached for this booking.",
            status_code=status.HTTP_409_CONFLICT,
        )

    min_hours = int(resched_cfg.get("min_hours_before", 48))
    hours_before = (ensure_utc(booking.starts_at) - utc_now()).total_seconds() / 3600.0
    if not is_priority_affected and hours_before < min_hours:
        raise AppError(
            ErrorCode.LEAD_TIME_TOO_SHORT,
            f"Bookings can only be rescheduled at least {min_hours} hours before the event start.",
            details={"min_hours_before": min_hours, "hours_before_start": round(hours_before, 2)},
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    new_start = ensure_utc(payload.starts_at)
    new_end = ensure_utc(payload.ends_at)
    await avail_service.validate_booking_slot(
        db,
        redis,
        venue=venue,
        starts_at=new_start,
        ends_at=new_end,
        attendees=booking.attendees,
        exclude_booking_id=booking.id,
        actor_user_id=user.id,
        enforce_lead_and_window=True,
        enforce_holds=True,
    )

    existing_addons = list(
        (await db.execute(select(BookingAddon).where(BookingAddon.booking_id == booking.id)))
        .scalars()
        .all()
    )
    quote = await pricing_bridge.calculate_quote_and_lock_addons(
        db,
        redis,
        venue=venue,
        renter_type=booking.renter_type,
        user=user,
        starts_at=new_start,
        ends_at=new_end,
        addons_req=[
            pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty)
            for a in existing_addons
        ],
        lock_and_decrement_stock=False,
    )

    old_start = ensure_utc(booking.starts_at)
    old_end = ensure_utc(booking.ends_at)
    old_total = int(booking.total_paise)
    reschedule_fee = 0 if is_priority_affected else int(resched_cfg.get("fee_paise", 0))
    new_total = quote.total_paise
    price_diff = (new_total + reschedule_fee) - old_total

    booking.starts_at = new_start
    booking.ends_at = new_end
    booking.price_snapshot = quote.snapshot
    booking.total_paise = new_total
    booking.reschedule_count += 1
    booking.version += 1

    res_venue_id = venue.id
    res_booking_id = booking.id
    try:
        async with db.begin_nested():
            await db.flush()
    except IntegrityError as exc:
        if _is_exclusion_violation(exc):
            await _raise_slot_unavailable_with_alternatives(
                db,
                redis,
                venue_id=res_venue_id,
                desired_start=new_start,
                desired_end=new_end,
                exclude_booking_id=res_booking_id,
                message="Target reschedule slot overlaps an existing booking.",
                cause=exc,
            )
        await db.rollback()
        raise

    dep = (
        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one_or_none()
    if dep is not None and booking.status != BookingStatus.CONFIRMED.value:
        dep.amount_paise = quote.deposit_paise

    captured_paise, refunded_paise, _ = await pricing_bridge.get_booking_payment_totals(db, booking.id)
    additional_due = 0
    refund_issued = 0
    refund_row = None

    if captured_paise > 0:
        if price_diff > 0:
            additional_due = price_diff
            booking.price_snapshot = {
                **(booking.price_snapshot or {}),
                "reschedule_balance_due_paise": additional_due,
            }
            deadline_hrs = int(
                await settings_service.get_setting_value(db, redis, "booking.payment_deadline_hours")
            )
            booking.payment_deadline = utc_now() + timedelta(hours=deadline_hrs)
        elif price_diff < 0:
            refund_target = min(abs(price_diff), max(0, captured_paise - refunded_paise))
            if refund_target > 0:
                refund_row = await pricing_bridge.execute_refund(
                    db,
                    adapters,
                    booking=booking,
                    amount_paise=refund_target,
                    reason=f"Partial refund on reschedule of {booking.reference}",
                    initiated_by=user.id,
                    release_deposit=False,
                    redis=redis,
                )
                if refund_row is not None:
                    refund_issued = refund_row.amount_paise

    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=user.id,
            type=BookingEventType.RESCHEDULED.value,
            from_status=booking.status,
            to_status=booking.status,
            note=payload.reason or "Booking rescheduled.",
            metadata_json={
                "old_starts_at": old_start.isoformat(),
                "old_ends_at": old_end.isoformat(),
                "new_starts_at": new_start.isoformat(),
                "new_ends_at": new_end.isoformat(),
                "old_total_paise": old_total,
                "new_total_paise": new_total,
                "reschedule_fee_paise": reschedule_fee,
                "price_diff_paise": price_diff,
                "additional_payment_due_paise": additional_due,
                "refund_issued_paise": refund_issued,
            },
        )
    )
    await audit_service.log(
        db,
        user,
        "booking.reschedule",
        "booking",
        booking.id,
        before={"starts_at": old_start.isoformat(), "ends_at": old_end.isoformat(), "total_paise": old_total},
        after={"starts_at": new_start.isoformat(), "ends_at": new_end.isoformat(), "total_paise": new_total},
        ip=ip,
        request_id=request_id,
    )
    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=user.id,
        booking_id=booking.id,
        event=NotificationEvent.RESCHEDULED,
        recipient_email=user.email,
        recipient_phone=user.phone,
        subject=f"Booking {booking.reference} rescheduled",
        body=f"Your booking {booking.reference} has been rescheduled to {new_start.isoformat()}.",
    )
    await pricing_bridge.dispatch_hod_alert_for_booking(
        db,
        adapters,
        redis,
        booking=booking,
        venue=venue,
        renter=user,
        event=NotificationEvent.RESCHEDULED,
        status_label="Rescheduled",
    )
    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="booking.rescheduled",
            payload={"booking_id": str(booking.id), "reference": booking.reference},
            actor_id=user.id,
            publish_realtime=True,
        )
    )
    return BookingRescheduleResponse(
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        version=booking.version,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        old_total_paise=old_total,
        new_total_paise=new_total,
        reschedule_fee_paise=reschedule_fee,
        price_diff_paise=price_diff,
        additional_payment_due_paise=additional_due,
        refund_issued_paise=refund_issued,
        refund_id=refund_row.id if refund_row else None,
        price_snapshot=booking.price_snapshot,
    )


async def acknowledge_conditions(
    db: AsyncSession,
    *,
    user: User,
    booking_id: uuid.UUID,
) -> RenterBookingDetailRead:
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    if not booking.conditions:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "No approval conditions are attached to this booking.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )
    booking.conditions_acknowledged_at = utc_now()
    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=user.id,
            type=BookingEventType.NOTE_ADDED.value,
            note="Renter acknowledged approval conditions.",
            metadata_json={"conditions_acknowledged": True},
        )
    )
    await db.commit()
    return await _build_renter_booking_detail(db, booking.id)


async def request_callback(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    user: User,
    booking_id: uuid.UUID,
    payload: CallbackRequestCreate,
) -> CallbackRequestRead:
    enabled = bool(
        await settings_service.get_setting_value(db, redis, "flags.callback_requests_enabled")
    )
    if not enabled:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Callback requests are currently disabled.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)

    phone = (payload.phone or user.phone or "").strip()
    if not phone:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Phone number is required to schedule a callback.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    cb = CallbackRequest(
        user_id=user.id,
        booking_id=booking.id,
        name=(payload.name or user.name).strip(),
        phone=phone,
        email=user.email,
        preferred_slot=payload.preferred_slot,
        notes=payload.notes,
        status=CallbackStatus.PENDING.value,
    )
    db.add(cb)
    booking.callback_requested = True
    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=user.id,
            type=BookingEventType.CALLBACK_REQUESTED.value,
            note=payload.notes or f"Callback requested ({payload.preferred_slot or 'any slot'}).",
        )
    )
    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=None,
        booking_id=booking.id,
        event=NotificationEvent.CALLBACK_REQUESTED,
        recipient_email="principal@sjbit.edu.in",
        subject=f"Callback requested for {booking.reference}",
        body=f"{cb.name} ({cb.phone}) requested a callback for booking {booking.reference}.",
    )
    await db.commit()
    return CallbackRequestRead.model_validate(cb)


def sign_booking_pass_token(booking: Booking) -> str:
    settings = get_settings()
    payload = {
        "bid": str(booking.id),
        "ref": booking.reference,
        "vid": str(booking.venue_id),
        "uid": str(booking.user_id),
        "exp": int(ensure_utc(booking.ends_at).timestamp()) + 86400,
    }
    raw_b64 = base64.urlsafe_b64encode(
        json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    ).decode("ascii").rstrip("=")
    sig = hmac.new(
        settings.secret_key.encode("utf-8"), raw_b64.encode("ascii"), hashlib.sha256
    ).hexdigest()
    return f"{raw_b64}.{sig}"


async def get_booking_pass(
    db: AsyncSession, *, user: User, booking_id: uuid.UUID
) -> BookingPassRead:
    booking = await repository.get_booking_by_id(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(ErrorCode.FORBIDDEN, "You do not have access to this booking.", status_code=403)
    if booking.status not in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            "Entry pass is available only for confirmed or completed bookings.",
            status_code=status.HTTP_409_CONFLICT,
        )
    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    assert venue is not None
    token = sign_booking_pass_token(booking)
    return BookingPassRead(
        token=token,
        qr_payload=f"sjbvenue://pass/verify/{token}",
        booking_id=booking.id,
        reference=booking.reference,
        venue_id=booking.venue_id,
        venue_name=venue.name,
        renter_name=user.name,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        attendees=booking.attendees,
        status=booking.status,
    )


async def verify_booking_pass(
    db: AsyncSession, *, staff: StaffContext, token: str
) -> PassVerifyResponse:
    settings = get_settings()
    if token.startswith("SJB-PASS:"):
        parts = token.split(":")
        if len(parts) != 3:
            return PassVerifyResponse(valid=False, reason="Malformed pass token.")
        _prefix, ref, sig = parts
        booking_row = (
            await db.execute(select(Booking).where(Booking.reference == ref))
        ).scalar_one_or_none()
        if booking_row is None:
            return PassVerifyResponse(valid=False, reason="Booking not found.")
        msg = f"{booking_row.id.hex}:{booking_row.reference}".encode()
        expected = hmac.new(
            settings.secret_key.encode("utf-8"), msg, hashlib.sha256
        ).hexdigest()[:16]
        if not hmac.compare_digest(expected, sig):
            return PassVerifyResponse(valid=False, reason="Invalid pass signature.")
        booking_id = booking_row.id
    else:
        if "." not in token:
            return PassVerifyResponse(valid=False, reason="Malformed pass token.")
        raw_b64, sig = token.rsplit(".", 1)
        expected_sig = hmac.new(
            settings.secret_key.encode("utf-8"), raw_b64.encode("ascii"), hashlib.sha256
        ).hexdigest()
        if not hmac.compare_digest(expected_sig, sig):
            return PassVerifyResponse(valid=False, reason="Invalid pass signature.")

        try:
            padded = raw_b64 + "=" * (-len(raw_b64) % 4)
            payload = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8"))
            booking_id = uuid.UUID(str(payload["bid"]))
        except (binascii.Error, UnicodeDecodeError, json.JSONDecodeError, KeyError, ValueError):
            return PassVerifyResponse(valid=False, reason="Corrupted pass payload.")

    loaded = await approvals_repo.get_booking_with_relations(db, booking_id)
    if loaded is None:
        return PassVerifyResponse(valid=False, reason="Booking not found.")
    booking, venue, renter, _profile = loaded
    staff.assert_venue_access(booking.venue_id)
    if booking.status not in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}:
        return PassVerifyResponse(
            valid=False,
            booking_id=booking.id,
            reference=booking.reference,
            status=booking.status,
            reason=f"Booking status '{booking.status}' is not valid for entry.",
        )

    return PassVerifyResponse(
        valid=True,
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        venue_id=venue.id,
        venue_name=venue.name,
        renter_name=renter.name,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        attendees=booking.attendees,
    )


async def create_internal_booking(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: InternalBookingCreateRequest,
    redis: Redis | None = None,
    adapters: AdapterRegistry | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> RenterBookingDetailRead:
    staff.assert_venue_access(payload.venue_id)
    venue = await avail_repo.get_venue(db, payload.venue_id, include_hidden=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

    starts_utc = ensure_utc(payload.starts_at)
    ends_utc = ensure_utc(payload.ends_at)
    details = dict(payload.event_details)
    details.setdefault("title", payload.title.strip())
    ai_summary, ai_keyword = pricing_bridge.derive_booking_ai_summary_and_keyword(
        details,
        venue_name=venue.name,
        attendees=payload.attendees,
        organisation="SJB Institute of Technology",
    )
    details.setdefault("ai_summary", ai_summary)
    details.setdefault("ai_keyword", ai_keyword)

    now = utc_now()
    booking = Booking(
        user_id=staff.user.id,
        venue_id=venue.id,
        renter_type=RenterCategory.INTERNAL.value,
        starts_at=starts_utc,
        ends_at=ends_utc,
        buffer_minutes=venue.buffer_minutes,
        status=BookingStatus.CONFIRMED.value,
        version=1,
        price_snapshot={"total_paise": 0, "is_internal": True, "currency": "INR"},
        total_paise=0,
        event_details=details,
        attendees=payload.attendees,
        is_internal=True,
        internal_notes=payload.internal_notes,
        confirmed_at=now,
    )
    try:
        async with db.begin_nested():
            db.add(booking)
            await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        if _is_exclusion_violation(exc):
            raise AppError(
                ErrorCode.SLOT_UNAVAILABLE,
                "Requested internal slot overlaps an active booking.",
                status_code=status.HTTP_409_CONFLICT,
            ) from exc
        raise

    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=staff.user.id,
            type=BookingEventType.CONFIRMED.value,
            to_status=BookingStatus.CONFIRMED.value,
            note=f"Internal event created: {payload.title}",
        )
    )
    await audit_service.log(
        db,
        staff.user,
        "booking.internal_create",
        "booking",
        booking.id,
        after={"reference": booking.reference, "venue_id": str(venue.id), "title": payload.title},
        ip=ip,
        request_id=request_id,
    )
    target_redis = redis or get_redis_client()
    target_adapters = adapters or get_adapters()
    await pricing_bridge.enqueue_booking_notification(
        db,
        target_adapters,
        target_redis,
        user_id=staff.user.id,
        booking_id=booking.id,
        event=NotificationEvent.PAYMENT_RECEIVED,
        recipient_email=staff.user.email,
        recipient_phone=staff.user.phone,
        subject=f"Internal booking confirmed: {booking.reference} ({venue.name})",
        body=f"Internal event '{payload.title}' confirmed at {venue.name} ({booking.reference}).",
    )
    await pricing_bridge.enqueue_booking_notification(
        db,
        target_adapters,
        target_redis,
        user_id=None,
        booking_id=booking.id,
        event=NotificationEvent.REQUEST_RECEIVED_STAFF,
        recipient_email="principal@sjbit.edu.in",
        subject=f"Internal booking created: {booking.reference} ({venue.name})",
        body=f"{staff.user.name} booked internal event '{payload.title}' at {venue.name}.",
        context={"skip_escalation_sms": True},
    )
    await pricing_bridge.dispatch_hod_alert_for_booking(
        db,
        target_adapters,
        target_redis,
        booking=booking,
        venue=venue,
        renter=staff.user,
        event=NotificationEvent.BOOKING_REQUESTED,
        status_label="Internal Event Confirmed",
    )
    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="booking.internal_created",
            payload={"booking_id": str(booking.id), "venue_id": str(venue.id)},
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return await _build_renter_booking_detail(db, booking.id)


async def create_priority_reservation(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    payload: PriorityReservationCreateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> PriorityReservationResponse:
    """Principal priority reservation: creates institute_priority block and flags overlapping bookings."""
    staff.assert_venue_access(payload.venue_id)
    venue = await avail_repo.get_venue(db, payload.venue_id, include_hidden=True)
    if venue is None:
        raise AppError(ErrorCode.NOT_FOUND, "Venue not found.", status_code=404)

    starts_utc = ensure_utc(payload.starts_at)
    ends_utc = ensure_utc(payload.ends_at)

    blk = Block(
        venue_id=venue.id,
        range=build_pg_tstzrange(starts_utc, ends_utc, buffer_minutes=0),
        reason=BlockReason.PRIORITY_RESERVATION.value,
        title=payload.title.strip(),
        notes=payload.notes,
        created_by=staff.user.id,
        is_active=True,
    )
    try:
        async with db.begin_nested():
            db.add(blk)
            await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        if _is_exclusion_violation(exc):
            raise AppError(
                ErrorCode.SLOT_UNAVAILABLE,
                "Priority reservation overlaps an existing active block.",
                status_code=status.HTTP_409_CONFLICT,
            ) from exc
        raise

    cfg = await _effective_cancellation_config(db, redis, venue)
    priority_refund_pct = int(cfg.get("institute_priority_refund_percent", 100))

    overlaps = await avail_repo.list_overlapping_bookings(
        db,
        venue_id=venue.id,
        starts_at=starts_utc,
        ends_at=ends_utc,
        buffer_minutes=0,
        with_renter=True,
    )
    affected_list: list[AffectedBookingRead] = []
    for booking, _renter_name in overlaps:
        renter = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one()
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=BookingEventType.PRIORITY_AFFECTED.value,
                note=f"Flagged by institute priority reservation: {payload.title}",
                metadata_json={
                    "block_id": str(blk.id),
                    "refund_percent": priority_refund_pct,
                    "options": ["reschedule_with_priority", "cancel_with_full_refund"],
                },
            )
        )
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=NotificationEvent.PRIORITY_RESERVATION_AFFECTED,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Important notice regarding booking {booking.reference}",
            body=(
                f"Your booking {booking.reference} for {venue.name} overlaps an institute priority event "
                f"({payload.title}). You may reschedule with priority or cancel for a {priority_refund_pct}% refund."
            ),
        )
        affected_list.append(
            AffectedBookingRead(
                booking_id=booking.id,
                reference=booking.reference,
                user_id=renter.id,
                renter_name=renter.name,
                renter_email=renter.email,
                starts_at=booking.starts_at,
                ends_at=booking.ends_at,
                status=booking.status,
                refund_percent=priority_refund_pct,
                options=["reschedule_with_priority", "cancel_with_full_refund"],
            )
        )

    await audit_service.log(
        db,
        staff.user,
        "priority.reserve",
        "block",
        blk.id,
        after={
            "venue_id": str(venue.id),
            "title": blk.title,
            "affected_booking_ids": [str(a.booking_id) for a in affected_list],
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()

    undo_token = secrets.token_urlsafe(24)
    undo_expires_at = utc_now() + timedelta(seconds=PRIORITY_UNDO_SECONDS)
    await redis.set(
        f"{PRIORITY_UNDO_PREFIX}{undo_token}",
        json.dumps({"block_id": str(blk.id), "actor_id": str(staff.user.id)}),
        ex=PRIORITY_UNDO_SECONDS,
    )
    await event_bus.publish(
        DomainEvent(
            name="priority.reserved",
            payload={
                "block_id": str(blk.id),
                "venue_id": str(venue.id),
                "affected_count": len(affected_list),
            },
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return PriorityReservationResponse(
        block_id=blk.id,
        venue_id=blk.venue_id,
        starts_at=starts_utc,
        ends_at=ends_utc,
        reason=blk.reason,
        title=blk.title,
        affected_bookings=affected_list,
        undo_token=undo_token,
        undo_expires_at=undo_expires_at,
    )


async def undo_priority_reservation(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    block_id: uuid.UUID,
    undo_token: str,
    ip: str | None = None,
    request_id: str | None = None,
) -> None:
    raw = await redis.getdel(f"{PRIORITY_UNDO_PREFIX}{undo_token}")
    if raw is None:
        raise AppError(
            ErrorCode.CONFLICT,
            "Priority reservation undo window has expired or token is invalid.",
            status_code=status.HTTP_409_CONFLICT,
        )
    data = json.loads(raw)
    if str(data.get("block_id")) != str(block_id):
        raise AppError(ErrorCode.CONFLICT, "Undo token mismatch.", status_code=status.HTTP_409_CONFLICT)

    blk = await avail_repo.get_block_by_id(db, block_id)
    if blk is None or not blk.is_active:
        raise AppError(ErrorCode.NOT_FOUND, "Priority block not found.", status_code=404)
    blk.is_active = False
    await audit_service.log(
        db,
        staff.user,
        "priority.undo",
        "block",
        blk.id,
        before={"is_active": True},
        after={"is_active": False},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()


async def override_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    payload: BookingOverrideRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> RenterBookingDetailRead:
    booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)

    if payload.expected_version is not None and booking.version != payload.expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": payload.expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    from_status = BookingStatus(booking.status)
    now = utc_now()
    reason_text = payload.reason.strip()
    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    assert venue is not None

    if payload.action == "move_schedule":
        if payload.starts_at is None or payload.ends_at is None:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "starts_at and ends_at are required for move_schedule override.",
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        new_start = ensure_utc(payload.starts_at)
        new_end = ensure_utc(payload.ends_at)
        if new_end <= new_start:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "ends_at must be strictly after starts_at.",
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
        booking.starts_at = new_start
        booking.ends_at = new_end
        booking.version += 1
        ov_venue_id = venue.id
        ov_booking_id = booking.id
        try:
            async with db.begin_nested():
                await db.flush()
        except IntegrityError as exc:
            if _is_exclusion_violation(exc):
                await _raise_slot_unavailable_with_alternatives(
                    db,
                    redis,
                    venue_id=ov_venue_id,
                    desired_start=new_start,
                    desired_end=new_end,
                    exclude_booking_id=ov_booking_id,
                    message="Override schedule overlaps an active booking.",
                    cause=exc,
                )
            await db.rollback()
            raise
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=BookingEventType.RESCHEDULED.value,
                from_status=from_status.value,
                to_status=from_status.value,
                note=f"Principal override move: {reason_text}",
                metadata_json={"override": True},
            )
        )
    else:
        target_map = {
            "force_approve": BookingStatus.APPROVED,
            "force_confirm": BookingStatus.CONFIRMED,
            "force_reject": BookingStatus.REJECTED,
            "force_cancel": BookingStatus.CANCELLED,
        }
        to_status = target_map[payload.action]
        assert_transition(
            TransitionContext(
                from_status=from_status,
                to_status=to_status,
                actor="staff",
                trigger=BookingTrigger.OVERRIDE,
                reason=reason_text,
                override_authorized=True,
            )
        )
        # If restoring a rejected/cancelled/expired booking into a slot-blocking status, flush inside savepoint to guard exclusion constraint
        if to_status.value in SLOT_BLOCKING_VALUES and from_status.value not in SLOT_BLOCKING_VALUES:
            booking.status = to_status.value
            try:
                async with db.begin_nested():
                    await db.flush()
            except IntegrityError as exc:
                await db.rollback()
                if _is_exclusion_violation(exc):
                    raise AppError(
                        ErrorCode.SLOT_UNAVAILABLE,
                        "Cannot override booking back into active state because the slot was taken.",
                        status_code=status.HTTP_409_CONFLICT,
                    ) from exc
                raise
        elif to_status.value not in SLOT_BLOCKING_VALUES and from_status.value in SLOT_BLOCKING_VALUES:
            await pricing_bridge.restock_booking_addons(db, booking.id)

        booking.status = to_status.value
        booking.version += 1
        if to_status == BookingStatus.APPROVED:
            deadline_hrs = int(
                await settings_service.get_setting_value(db, redis, "booking.payment_deadline_hours")
            )
            booking.payment_deadline = now + timedelta(hours=deadline_hrs)
        elif to_status == BookingStatus.CONFIRMED:
            booking.confirmed_at = booking.confirmed_at or now
        elif to_status == BookingStatus.CANCELLED:
            booking.cancelled_at = now
            booking.cancellation_reason = reason_text

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=event_type_for_transition(from_status, to_status).value,
                from_status=from_status.value,
                to_status=to_status.value,
                note=f"Principal override ({payload.action}): {reason_text}",
                metadata_json={"override": True, "action": payload.action},
            )
        )

    await audit_service.log(
        db,
        staff.user,
        f"booking.override.{payload.action}",
        "booking",
        booking.id,
        before={"status": from_status.value},
        after={"status": booking.status, "reason": reason_text, "version": booking.version},
        ip=ip,
        request_id=request_id,
    )
    renter = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one()
    override_map: dict[str, tuple[NotificationEvent, str]] = {
        "move_schedule": (NotificationEvent.RESCHEDULED, "Schedule Overridden"),
        "force_approve": (NotificationEvent.APPROVED_PAY_NOW, "Force Approved"),
        "force_confirm": (NotificationEvent.PAYMENT_RECEIVED, "Force Confirmed"),
        "force_reject": (NotificationEvent.REJECTED, "Force Rejected"),
        "force_cancel": (NotificationEvent.CANCELLED, "Force Cancelled"),
    }
    ov_event, ov_label = override_map[payload.action]
    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=renter.id,
        booking_id=booking.id,
        event=ov_event,
        recipient_email=renter.email,
        recipient_phone=renter.phone,
        subject=f"Booking {booking.reference} updated by Principal ({ov_label})",
        body=f"Your booking {booking.reference} for {venue.name} was updated ({ov_label}): {reason_text}",
        context={"reason": reason_text},
    )
    await pricing_bridge.enqueue_booking_notification(
        db,
        adapters,
        redis,
        user_id=None,
        booking_id=booking.id,
        event=NotificationEvent.REQUEST_RECEIVED_STAFF,
        recipient_email="principal@sjbit.edu.in",
        subject=f"Principal override ({ov_label}): {booking.reference}",
        body=f"Principal applied {ov_label} to {booking.reference} ({venue.name}): {reason_text}",
        context={"reason": reason_text, "skip_escalation_sms": True},
    )
    await pricing_bridge.dispatch_hod_alert_for_booking(
        db,
        adapters,
        redis,
        booking=booking,
        venue=venue,
        renter=renter,
        event=ov_event,
        status_label=ov_label,
    )
    await db.commit()
    await event_bus.publish(
        DomainEvent(
            name="booking.overridden",
            payload={"booking_id": str(booking.id), "action": payload.action, "status": booking.status},
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return await _build_renter_booking_detail(db, booking.id)
