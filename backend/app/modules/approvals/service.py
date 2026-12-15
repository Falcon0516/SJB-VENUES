"""Approvals, escalation management, staff queue, decision locking, and undo service."""

import json
import secrets
import uuid
from datetime import datetime, timedelta
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings, get_settings
from app.core.database import new_uuid7
from app.core.enums import (
    ApprovalDecision,
    BookingEventType,
    BookingStatus,
    ErrorCode,
    NotificationDeliveryStatus,
    NotificationEvent,
    StaffRoleName,
)
from app.core.errors import AppError
from app.core.events import DomainEvent, event_bus
from app.core.logging import get_logger
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Booking, BookingEvent
from app.core.models.content import NotificationLog
from app.core.models.payments import Payment
from app.core.models.venues import ApprovalPolicy, EscalationRule
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.time import ensure_utc, utc_now
from app.modules.approvals import checks as auto_checks
from app.modules.approvals import escalation, policy_engine, repository
from app.modules.approvals.schemas import (
    ApprovalPolicyCreate,
    ApprovalPolicyRead,
    ApprovalPolicyUpdate,
    ApprovalProgressRead,
    ApprovalStepProgressRead,
    BookingDecisionRequest,
    BookingDecisionResponse,
    BulkDecisionItemResult,
    BulkDecisionRequest,
    BulkDecisionResponse,
    EscalationMatchRead,
    EscalationRuleCreate,
    EscalationRuleRead,
    EscalationRuleUpdate,
    EscalationTestRequest,
    EscalationTestResponse,
    RenterHistoryRead,
    RenterSummaryRead,
    SavedViewCreate,
    SavedViewRead,
    SLAInfoRead,
    StaffBookingDetailRead,
    StaffBookingDocumentRead,
    StaffBookingEventRead,
    StaffBookingSummaryRead,
)
from app.modules.audit import service as audit_service
from app.modules.availability import repository as avail_repo
from app.modules.availability import service as avail_service
from app.modules.bookings import pricing_bridge
from app.modules.bookings.state_machine import (
    BookingTrigger,
    TransitionContext,
    assert_transition,
    event_type_for_transition,
)
from app.modules.rbac.deps import StaffContext
from app.modules.settings import service as settings_service

logger = get_logger(__name__)

UNDO_KEY_PREFIX = "approval:undo:"
UNDO_GRACE_SECONDS = 6


def _rule_to_read(rule: EscalationRule) -> EscalationRuleRead:
    return EscalationRuleRead(
        id=rule.id,
        name=rule.name,
        match=rule.match,
        conditions=rule.conditions,
        effect=rule.effect,
        priority=rule.priority,
        is_active=rule.is_active,
        version=rule.version,
        summary=escalation.summarize_rule(
            name=rule.name,
            match=rule.match,
            conditions=rule.conditions,
            effect=rule.effect,
        ),
        created_at=rule.created_at,
        updated_at=rule.updated_at,
    )


def _progress_to_schema(progress: policy_engine.ApprovalProgress) -> ApprovalProgressRead:
    return ApprovalProgressRead(
        policy_id=progress.policy_id,
        policy_name=progress.policy_name,
        mode=progress.mode,
        total_steps=progress.total_steps,
        completed_steps=progress.completed_steps,
        steps=[
            ApprovalStepProgressRead(
                id=s.id,
                step_order=s.step_order,
                required_role=s.required_role,
                status=s.status,
                decided_by=s.decided_by,
                decided_by_name=s.decided_by_name,
                role=s.role,
                decision=s.decision,
                reason=s.reason,
                conditions=list(s.conditions),
                decided_at=s.decided_at,
            )
            for s in progress.steps
        ],
        allowed_roles_now=list(progress.allowed_roles_now),
        assigned_to_role=progress.assigned_to_role,
        block_admin_only=progress.block_admin_only,
        is_satisfied=progress.is_satisfied,
        is_rejected=progress.is_rejected,
        next_actor=progress.next_actor,
        summary_text=progress.summary_text,
    )


def _build_sla_info(booking: Booking) -> SLAInfoRead:
    snap = booking.approval_policy_snapshot or {}
    sla_hours = int(snap.get("sla_hours", 48))
    ref = ensure_utc(booking.submitted_at or booking.created_at)
    waiting_hours = max(0.0, (utc_now() - ref).total_seconds() / 3600.0)
    is_pending = booking.status in {
        BookingStatus.REQUESTED.value,
        BookingStatus.UNDER_REVIEW.value,
        BookingStatus.NEEDS_CHANGES.value,
    }
    is_breached = is_pending and waiting_hours >= sla_hours
    if waiting_hours >= 48:
        days = int(waiting_hours // 24)
        label = f"Waiting {days} days"
    elif waiting_hours >= 24:
        label = "Waiting 1 day"
    else:
        hrs = int(round(waiting_hours))
        label = f"Waiting {hrs} hour" if hrs == 1 else f"Waiting {hrs} hours"
    return SLAInfoRead(
        waiting_hours=round(waiting_hours, 1),
        sla_hours=sla_hours,
        is_breached=is_breached,
        label=label,
    )


async def list_escalation_rules(db: AsyncSession) -> list[EscalationRuleRead]:
    rows = await repository.list_escalation_rules(db, include_inactive=True)
    return [_rule_to_read(r) for r in rows]


async def create_escalation_rule(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: EscalationRuleCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> EscalationRuleRead:
    rule = EscalationRule(
        name=payload.name.strip(),
        match=payload.match.value,
        conditions=[c.model_dump(mode="json") for c in payload.conditions],
        effect=payload.effect.model_dump(mode="json"),
        priority=payload.priority,
        is_active=payload.is_active,
        version=1,
    )
    db.add(rule)
    await db.flush()
    await audit_service.log(
        db,
        staff.user,
        "escalation_rule.create",
        "escalation_rule",
        rule.id,
        after={"name": rule.name, "priority": rule.priority},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return _rule_to_read(rule)


async def update_escalation_rule(
    db: AsyncSession,
    *,
    staff: StaffContext,
    rule_id: uuid.UUID,
    payload: EscalationRuleUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> EscalationRuleRead:
    rule = await repository.get_escalation_rule(db, rule_id)
    if rule is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Escalation rule not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    before = {
        "name": rule.name,
        "match": rule.match,
        "conditions": rule.conditions,
        "effect": rule.effect,
        "priority": rule.priority,
        "is_active": rule.is_active,
        "version": rule.version,
    }
    if payload.name is not None:
        rule.name = payload.name.strip()
    if payload.match is not None:
        rule.match = payload.match.value
    if payload.conditions is not None:
        rule.conditions = [c.model_dump(mode="json") for c in payload.conditions]
    if payload.effect is not None:
        rule.effect = payload.effect.model_dump(mode="json")
    if payload.priority is not None:
        rule.priority = payload.priority
    if payload.is_active is not None:
        rule.is_active = payload.is_active
    rule.version += 1

    await audit_service.log(
        db,
        staff.user,
        "escalation_rule.update",
        "escalation_rule",
        rule.id,
        before=before,
        after={"name": rule.name, "priority": rule.priority, "version": rule.version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return _rule_to_read(rule)


async def delete_escalation_rule(
    db: AsyncSession,
    *,
    staff: StaffContext,
    rule_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> None:
    rule = await repository.get_escalation_rule(db, rule_id)
    if rule is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Escalation rule not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    rule.is_active = False
    rule.archived_at = utc_now()
    await audit_service.log(
        db,
        staff.user,
        "escalation_rule.delete",
        "escalation_rule",
        rule.id,
        before={"name": rule.name},
        after={"archived": True},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()


async def test_escalation_rules(
    db: AsyncSession,
    *,
    payload: EscalationTestRequest,
) -> EscalationTestResponse:
    venue_tags = list(payload.venue_tags)
    venue_name: str | None = None
    base_policy_id = payload.base_policy_id

    if payload.venue_id is not None:
        venue = await avail_repo.get_venue(db, payload.venue_id, include_hidden=True)
        if venue is not None:
            venue_name = venue.name
            if not venue_tags:
                venue_tags = list(venue.tags or [])
            if base_policy_id is None:
                base_policy_id = venue.approval_policy_id

    policies = await repository.list_approval_policies(db, include_inactive=False)
    policy_names = {p.id: p.name for p in policies}
    base_policy = (
        next((p for p in policies if p.id == base_policy_id), None)
        if base_policy_id
        else next((p for p in policies if p.is_default), None)
    )

    rules = await repository.list_escalation_rules(db, include_inactive=False)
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
        venue_id=payload.venue_id,
        venue_name=venue_name,
        venue_tags=venue_tags,
        renter_type=payload.renter_type,
        attendees=payload.attendees,
        starts_at=payload.starts_at,
        ends_at=payload.ends_at,
        duration_hours=payload.duration_hours,
        duration_days=payload.duration_days,
        total_paise=payload.total_paise,
        addons_total_paise=payload.addons_total_paise,
        days_ahead=payload.days_ahead,
        is_weekend=payload.is_weekend,
        event_type=payload.event_type,
    )
    ev = escalation.evaluate_escalation_rules(
        specs,
        ctx,
        base_policy_name=base_policy.name if base_policy else None,
        policy_names_by_id=policy_names,
    )
    resulting_id = ev.forced_policy_id or (base_policy.id if base_policy else None)
    resulting_name = (
        policy_names.get(resulting_id) if resulting_id else (base_policy.name if base_policy else None)
    )
    return EscalationTestResponse(
        needs_principal=ev.needs_principal,
        block_admin_only=ev.block_admin_only,
        forced_policy_id=ev.forced_policy_id,
        resulting_policy_id=resulting_id,
        resulting_policy_name=resulting_name,
        matched_rules=[
            EscalationMatchRead(
                rule_id=m.rule_id,
                rule_name=m.rule_name,
                priority=m.priority,
                effect=m.effect,
                explanation=m.explanation,
            )
            for m in ev.matches
        ],
        plain_language_outcome=ev.plain_language_outcome,
    )


async def list_approval_policies(db: AsyncSession) -> list[ApprovalPolicyRead]:
    rows = await repository.list_approval_policies(db, include_inactive=True)
    return [ApprovalPolicyRead.model_validate(r) for r in rows]


async def create_approval_policy(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: ApprovalPolicyCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> ApprovalPolicyRead:
    existing = (
        await db.execute(select(ApprovalPolicy).where(ApprovalPolicy.name == payload.name.strip()))
    ).scalar_one_or_none()
    if existing is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            f"Approval policy '{payload.name}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        )

    if payload.is_default:
        await db.execute(update(ApprovalPolicy).values(is_default=False))

    policy = ApprovalPolicy(
        name=payload.name.strip(),
        description=payload.description,
        mode=payload.mode.value,
        steps=[s.model_dump() for s in payload.steps],
        reject_by_any=payload.reject_by_any,
        sla_hours=payload.sla_hours,
        auto_expire_hours=payload.auto_expire_hours,
        payment_deadline_hours=payload.payment_deadline_hours,
        is_default=payload.is_default,
        is_active=payload.is_active,
    )
    db.add(policy)
    await db.flush()
    await audit_service.log(
        db,
        staff.user,
        "approval_policy.create",
        "approval_policy",
        policy.id,
        after={"name": policy.name, "mode": policy.mode},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return ApprovalPolicyRead.model_validate(policy)


async def update_approval_policy(
    db: AsyncSession,
    *,
    staff: StaffContext,
    policy_id: uuid.UUID,
    payload: ApprovalPolicyUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> ApprovalPolicyRead:
    policy = await repository.get_approval_policy(db, policy_id)
    if policy is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Approval policy not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    before = {"name": policy.name, "mode": policy.mode, "steps": policy.steps}
    if payload.is_default is True:
        await db.execute(update(ApprovalPolicy).values(is_default=False))
    if payload.name is not None:
        policy.name = payload.name.strip()
    if payload.description is not None:
        policy.description = payload.description
    if payload.mode is not None:
        policy.mode = payload.mode.value
    if payload.steps is not None:
        policy.steps = [s.model_dump() for s in payload.steps]
    if payload.reject_by_any is not None:
        policy.reject_by_any = payload.reject_by_any
    if payload.sla_hours is not None:
        policy.sla_hours = payload.sla_hours
    if payload.auto_expire_hours is not None:
        policy.auto_expire_hours = payload.auto_expire_hours
    if payload.payment_deadline_hours is not None:
        policy.payment_deadline_hours = payload.payment_deadline_hours
    if payload.is_default is not None:
        policy.is_default = payload.is_default
    if payload.is_active is not None:
        policy.is_active = payload.is_active

    await audit_service.log(
        db,
        staff.user,
        "approval_policy.update",
        "approval_policy",
        policy.id,
        before=before,
        after={"name": policy.name, "mode": policy.mode, "steps": policy.steps},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return ApprovalPolicyRead.model_validate(policy)


async def delete_approval_policy(
    db: AsyncSession,
    *,
    staff: StaffContext,
    policy_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> None:
    policy = await repository.get_approval_policy(db, policy_id)
    if policy is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Approval policy not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    if policy.is_default:
        raise AppError(
            ErrorCode.CONFLICT,
            "Cannot delete the default approval policy. Set another default first.",
            status_code=status.HTTP_409_CONFLICT,
        )
    policy.is_active = False
    policy.archived_at = utc_now()
    await audit_service.log(
        db,
        staff.user,
        "approval_policy.delete",
        "approval_policy",
        policy.id,
        before={"name": policy.name},
        after={"archived": True},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()


async def list_saved_views(db: AsyncSession, *, staff: StaffContext) -> list[SavedViewRead]:
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == staff.user.id))
    ).scalar_one_or_none()
    raw_views = (profile.extra or {}).get("staff_saved_views", []) if profile else []
    return [SavedViewRead.model_validate(item) for item in raw_views if isinstance(item, dict)]


async def create_saved_view(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: SavedViewCreate,
) -> SavedViewRead:
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == staff.user.id))
    ).scalar_one_or_none()
    if profile is None:
        profile = Profile(user_id=staff.user.id, extra={})
        db.add(profile)
        await db.flush()
    extra = dict(profile.extra or {})
    views = list(extra.get("staff_saved_views", []))
    view = SavedViewRead(
        id=str(new_uuid7()),
        name=payload.name.strip(),
        filters=payload.filters,
        created_at=utc_now(),
    )
    views.append(view.model_dump(mode="json"))
    extra["staff_saved_views"] = views
    profile.extra = extra
    await db.commit()
    return view


async def delete_saved_view(
    db: AsyncSession,
    *,
    staff: StaffContext,
    view_id: str,
) -> None:
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == staff.user.id))
    ).scalar_one_or_none()
    if profile is None:
        raise AppError(ErrorCode.NOT_FOUND, "Saved view not found.", status_code=404)
    extra = dict(profile.extra or {})
    views = [v for v in extra.get("staff_saved_views", []) if v.get("id") != view_id]
    if len(views) == len(extra.get("staff_saved_views", [])):
        raise AppError(ErrorCode.NOT_FOUND, "Saved view not found.", status_code=404)
    extra["staff_saved_views"] = views
    profile.extra = extra
    await db.commit()


def _resolve_booking_summary_fields(
    booking: Booking,
    *,
    venue_name: str,
    profile_org: str | None,
) -> tuple[str, str | None, str | None, str | None, str, str]:
    ed = booking.event_details or {}
    event_title = (
        str(ed.get("title") or ed.get("event_name") or "").strip()
        or booking.reference
        or "Campus Event"
    )
    ed_org = str(ed.get("billing_name") or ed.get("organisation") or "").strip()
    prof_org = str(profile_org or "").strip()
    organisation = ed_org or prof_org or None
    purpose = str(ed.get("purpose") or "").strip() or None
    event_type = str(ed.get("event_type") or "").strip() or None
    ai_summary, ai_keyword = pricing_bridge.derive_booking_ai_summary_and_keyword(
        ed,
        venue_name=venue_name,
        attendees=booking.attendees,
        organisation=organisation,
        reference=booking.reference,
    )
    return event_title, organisation, purpose, event_type, ai_summary, ai_keyword


def _build_booking_summary(
    booking: Booking,
    *,
    venue_name: str,
    renter_name: str,
    profile_org: str | None,
) -> StaffBookingSummaryRead:
    event_title, organisation, purpose, event_type, ai_summary, ai_keyword = (
        _resolve_booking_summary_fields(
            booking, venue_name=venue_name, profile_org=profile_org
        )
    )
    return StaffBookingSummaryRead(
        id=booking.id,
        reference=booking.reference,
        venue_id=booking.venue_id,
        venue_name=venue_name,
        user_id=booking.user_id,
        renter_name=renter_name,
        renter_type=booking.renter_type,
        organisation=organisation,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        status=booking.status,
        version=booking.version,
        total_paise=booking.total_paise,
        attendees=booking.attendees,
        needs_principal=booking.needs_principal,
        assigned_to_role=(booking.approval_policy_snapshot or {}).get("assigned_to_role"),
        event_title=event_title,
        purpose=purpose,
        event_type=event_type,
        ai_summary=ai_summary,
        ai_keyword=ai_keyword,
        submitted_at=booking.submitted_at,
        created_at=booking.created_at,
        sla=_build_sla_info(booking),
    )


async def list_staff_bookings(
    db: AsyncSession,
    *,
    staff: StaffContext,
    statuses: list[str] | None,
    venue_id: uuid.UUID | None,
    date_from: datetime | None,
    date_to: datetime | None,
    renter_type: str | None,
    needs_principal: bool | None,
    min_amount: int | None,
    q: str | None,
    sort: str,
    cursor: str | None,
    limit: int,
) -> CursorPage[StaffBookingSummaryRead]:
    if venue_id is not None:
        staff.assert_venue_access(venue_id)
    decoded = decode_cursor(cursor)
    offset = int(decoded.get("offset", 0)) if decoded else 0

    rows = await repository.query_staff_bookings(
        db,
        allowed_venue_ids=staff.assigned_venue_ids,
        statuses=statuses,
        venue_id=venue_id,
        date_from=date_from,
        date_to=date_to,
        renter_type=renter_type,
        needs_principal=needs_principal,
        min_amount=min_amount,
        q=q,
        sort=sort,
        offset=offset,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor = encode_cursor({"offset": offset + limit}) if has_more else None

    items = [
        _build_booking_summary(
            booking,
            venue_name=venue_name,
            renter_name=renter_name,
            profile_org=organisation,
        )
        for booking, venue_name, renter_name, organisation in page_rows
    ]
    return CursorPage[StaffBookingSummaryRead](items=items, next_cursor=next_cursor)


async def _load_approval_progress_for_booking(
    db: AsyncSession, booking: Booking
) -> policy_engine.ApprovalProgress:
    approval_rows = await repository.list_current_round_approvals(db, booking.id)
    records = [
        policy_engine.ApprovalStepRecord(
            id=app.id,
            step_order=app.step_order,
            required_role=app.required_role,
            decided_by=app.decided_by,
            decided_by_name=decider_name,
            role=app.role,
            decision=app.decision,
            reason=app.reason,
            conditions=tuple(str(c) for c in (app.conditions or []))
            if isinstance(app.conditions, list)
            else (),
            decided_at=app.decided_at,
        )
        for app, decider_name in approval_rows
    ]
    assigned_to_role = (booking.approval_policy_snapshot or {}).get("assigned_to_role")
    return policy_engine.evaluate_progress(
        booking.approval_policy_snapshot,
        records,
        assigned_to_role=assigned_to_role,
    )


async def get_staff_booking_detail(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    settings: Settings | None = None,
) -> StaffBookingDetailRead:
    cfg = settings or get_settings()
    loaded = await repository.get_booking_with_relations(db, booking_id)
    if loaded is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    booking, venue, renter, profile = loaded
    staff.assert_venue_access(booking.venue_id)

    progress = await _load_approval_progress_for_booking(db, booking)
    checks = await auto_checks.run_automatic_checks(
        db, redis, booking=booking, venue=venue, renter=renter
    )
    events = await repository.list_booking_events(db, booking.id)
    addons = await repository.list_booking_addons(db, booking.id)
    docs = await repository.list_booking_documents(db, booking.id, renter.id)
    hist_total, hist_comp, hist_canc, hist_rej = await repository.get_renter_history_counts(
        db, renter.id, booking.id
    )

    base_api = f"{cfg.public_base_url.rstrip('/')}{cfg.api_prefix}"
    doc_reads: list[StaffBookingDocumentRead] = []
    for doc in docs:
        presigned_url = await adapters.storage.presign_get(
            bucket=cfg.s3_private_bucket, key=doc.storage_key
        )
        doc_reads.append(
            StaffBookingDocumentRead(
                id=doc.id,
                kind=doc.kind,
                filename=doc.filename,
                mime=doc.mime,
                size=doc.size,
                status=doc.status,
                preview_url=f"{base_api}/staff/documents/{doc.id}/download",
                presigned_url=presigned_url,
            )
        )

    timeline = [
        StaffBookingEventRead(
            id=ev.id,
            actor_id=ev.actor_id,
            actor_name=actor_name,
            type=ev.type,
            from_status=ev.from_status,
            to_status=ev.to_status,
            note=ev.note,
            metadata=ev.metadata_json,
            created_at=ev.created_at,
        )
        for ev, actor_name in events
    ]
    notes = [e for e in timeline if e.type == BookingEventType.NOTE_ADDED.value]
    call_logs = [e for e in timeline if e.type == BookingEventType.CALL_LOGGED.value]

    escalation_reasons = [
        str(m.get("explanation") or m.get("rule_name") or "")
        for m in (booking.escalation_matches or [])
        if isinstance(m, dict)
    ]
    event_title, resolved_org, purpose, event_type, ai_summary, ai_keyword = (
        _resolve_booking_summary_fields(
            booking,
            venue_name=venue.name,
            profile_org=profile.organisation if profile else None,
        )
    )

    return StaffBookingDetailRead(
        id=booking.id,
        reference=booking.reference,
        venue_id=booking.venue_id,
        venue_name=venue.name,
        venue_capacity=venue.capacity,
        renter=RenterSummaryRead(
            id=renter.id,
            name=renter.name,
            email=renter.email,
            phone=renter.phone,
            renter_type=renter.renter_type,
            is_verified=renter.is_verified,
            is_blocked=renter.is_blocked,
            organisation=resolved_org,
            profession=profile.profession if profile else None,
            gstin=profile.gstin if profile else None,
        ),
        renter_type=booking.renter_type,
        starts_at=booking.starts_at,
        ends_at=booking.ends_at,
        buffer_minutes=booking.buffer_minutes,
        status=booking.status,
        version=booking.version,
        total_paise=booking.total_paise,
        price_snapshot=booking.price_snapshot,
        event_details=booking.event_details,
        event_title=event_title,
        organisation=resolved_org,
        purpose=purpose,
        event_type=event_type,
        ai_summary=ai_summary,
        ai_keyword=ai_keyword,
        attendees=booking.attendees,
        needs_principal=booking.needs_principal,
        assigned_to_role=(booking.approval_policy_snapshot or {}).get("assigned_to_role"),
        escalation_reasons=escalation_reasons,
        escalation_matches=list(booking.escalation_matches or []),
        approval_progress=_progress_to_schema(progress),
        automatic_checks=checks,
        conditions=[str(c) for c in (booking.conditions or [])],
        conditions_acknowledged_at=booking.conditions_acknowledged_at,
        payment_deadline=booking.payment_deadline,
        hold_expires_at=booking.hold_expires_at,
        addons=[
            {
                "addon_id": str(a.addon_id),
                "name": a.addon_name_snapshot,
                "unit": a.unit,
                "qty": a.qty,
                "unit_price_paise": a.unit_price_paise,
                "total_paise": a.total_paise,
            }
            for a in addons
        ],
        documents=doc_reads,
        renter_history=RenterHistoryRead(
            total_bookings=hist_total,
            completed_bookings=hist_comp,
            cancelled_bookings=hist_canc,
            rejected_bookings=hist_rej,
        ),
        timeline=timeline,
        notes=notes,
        call_logs=call_logs,
        sla=_build_sla_info(booking),
        submitted_at=booking.submitted_at,
        confirmed_at=booking.confirmed_at,
        created_at=booking.created_at,
    )


async def open_booking_for_review(
    db: AsyncSession,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    expected_version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> BookingDecisionResponse:
    booking = await repository.get_booking_for_update(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)
    if booking.version != expected_version:
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking version conflict.",
            details={"expected_version": expected_version, "current_version": booking.version},
            status_code=status.HTTP_409_CONFLICT,
        )

    from_status = BookingStatus(booking.status)
    assert_transition(
        TransitionContext(
            from_status=from_status,
            to_status=BookingStatus.UNDER_REVIEW,
            actor="staff",
            trigger=BookingTrigger.OPEN_REVIEW,
        )
    )
    booking.status = BookingStatus.UNDER_REVIEW.value
    booking.version += 1
    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=staff.user.id,
            type=BookingEventType.OPENED_FOR_REVIEW.value,
            from_status=from_status.value,
            to_status=BookingStatus.UNDER_REVIEW.value,
            note="Opened for staff review.",
        )
    )
    await audit_service.log(
        db,
        staff.user,
        "booking.open_review",
        "booking",
        booking.id,
        before={"status": from_status.value},
        after={"status": booking.status, "version": booking.version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    progress = await _load_approval_progress_for_booking(db, booking)
    await event_bus.publish(
        DomainEvent(
            name="booking.updated",
            payload={"booking_id": str(booking.id), "status": booking.status},
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return BookingDecisionResponse(
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        version=booking.version,
        next_actor=progress.next_actor,
        assigned_to_role=progress.assigned_to_role,
        payment_deadline=booking.payment_deadline,
        conditions=[str(c) for c in (booking.conditions or [])],
        approval_progress=_progress_to_schema(progress),
    )


async def _enqueue_delayed_arq_notification(
    cancel_token_id: str,
    *,
    db: AsyncSession | None = None,
    redis: Redis | None = None,
    adapters: AdapterRegistry | None = None,
) -> None:
    """Schedule ARQ delayed delivery job (6s defer), falling back to immediate dispatch if ARQ fails."""
    try:
        from arq import create_pool
        from arq.connections import RedisSettings

        from app.core.config import get_settings

        pool = await create_pool(RedisSettings.from_dsn(get_settings().redis_url))
        try:
            await pool.enqueue_job(
                "deliver_delayed_booking_notification",
                cancel_token_id,
                _defer_by=timedelta(seconds=UNDO_GRACE_SECONDS),
                _job_id=f"notif:{cancel_token_id}",
            )
        finally:
            await pool.aclose()
    except Exception:
        logger.warning("arq_delayed_notification_enqueue_fallback", cancel_token_id=cancel_token_id)
        if db is not None and redis is not None and adapters is not None:
            try:
                from app.workers.jobs.bookings import run_deliver_delayed_notification

                await run_deliver_delayed_notification(db, redis, adapters, cancel_token_id)
            except Exception:
                logger.exception(
                    "arq_delayed_notification_fallback_failed",
                    cancel_token_id=cancel_token_id,
                )


async def decide_booking(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    payload: BookingDecisionRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> BookingDecisionResponse:
    """Apply an approval decision with SELECT ... FOR UPDATE + optimistic version lock + 6s undo."""
    if payload.action == ApprovalDecision.REJECT:
        if not payload.reason or len(payload.reason.strip()) < 10:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Rejection requires a reason of at least 10 characters.",
                details={"field": "reason"},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
    elif payload.action == ApprovalDecision.REQUEST_CHANGES:
        msg = (payload.reason or payload.note or "").strip()
        if not msg:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Requesting changes requires a message describing what to fix.",
                details={"field": "reason"},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )
    elif payload.action == ApprovalDecision.APPROVE_WITH_CONDITIONS:
        cleaned_conds = [c.strip() for c in payload.conditions if c.strip()]
        if not cleaned_conds:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "At least one condition must be specified when approving with conditions.",
                details={"field": "conditions"},
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            )

    booking = await repository.get_booking_for_update(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)

    approval_rows = await repository.list_current_round_approvals(db, booking.id)
    existing_decided = next(
        (
            (app, name)
            for app, name in reversed(approval_rows)
            if app.decision
            in {
                ApprovalDecision.APPROVE.value,
                ApprovalDecision.APPROVE_WITH_CONDITIONS.value,
                ApprovalDecision.REJECT.value,
            }
        ),
        None,
    )

    if booking.version != payload.expected_version:
        if booking.status in {
            BookingStatus.APPROVED.value,
            BookingStatus.REJECTED.value,
            BookingStatus.CONFIRMED.value,
        } and existing_decided is not None:
            dec_app, dec_name = existing_decided
            raise AppError(
                ErrorCode.ALREADY_DECIDED,
                f"This booking was already decided by {dec_name or 'another reviewer'}.",
                details={
                    "decided_by": str(dec_app.decided_by) if dec_app.decided_by else None,
                    "decided_by_name": dec_name,
                    "decided_at": dec_app.decided_at.isoformat() if dec_app.decided_at else None,
                    "decision": dec_app.decision,
                    "current_status": booking.status,
                    "current_version": booking.version,
                },
                status_code=status.HTTP_409_CONFLICT,
            )
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Booking was modified concurrently. Refresh and retry.",
            details={
                "expected_version": payload.expected_version,
                "current_version": booking.version,
                "current_status": booking.status,
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    from_status = BookingStatus(booking.status)
    if from_status in {
        BookingStatus.APPROVED,
        BookingStatus.REJECTED,
        BookingStatus.CONFIRMED,
        BookingStatus.COMPLETED,
        BookingStatus.CANCELLED,
        BookingStatus.EXPIRED,
    }:
        if existing_decided is not None and from_status in {
            BookingStatus.APPROVED,
            BookingStatus.REJECTED,
        }:
            dec_app, dec_name = existing_decided
            raise AppError(
                ErrorCode.ALREADY_DECIDED,
                f"This booking was already decided by {dec_name or 'another reviewer'}.",
                details={
                    "decided_by": str(dec_app.decided_by) if dec_app.decided_by else None,
                    "decided_by_name": dec_name,
                    "decided_at": dec_app.decided_at.isoformat() if dec_app.decided_at else None,
                    "decision": dec_app.decision,
                },
                status_code=status.HTTP_409_CONFLICT,
            )
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Cannot decide a booking in '{from_status.value}' status.",
            status_code=status.HTTP_409_CONFLICT,
        )

    progress_before = await _load_approval_progress_for_booking(db, booking)
    actor_decision_role = policy_engine.assert_actor_can_decide(
        action=payload.action,
        staff_roles=staff.roles,
        progress=progress_before,
        policy_snapshot=booking.approval_policy_snapshot,
    )

    renter = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one()
    venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
    now = utc_now()
    snap = dict(booking.approval_policy_snapshot or {})
    prev_snapshot = dict(snap)
    prev_conditions = list(booking.conditions or [])
    prev_deadline = booking.payment_deadline

    undo_token: str | None = None
    undo_expires_at: datetime | None = None
    notif_cancel_id: str | None = None
    target_step_snapshot: dict[str, Any] | None = None

    if payload.action == ApprovalDecision.FORWARD:
        to_status = BookingStatus.UNDER_REVIEW
        assert_transition(
            TransitionContext(
                from_status=from_status,
                to_status=to_status,
                actor="staff",
                trigger=BookingTrigger.FORWARD,
            )
        )
        snap["assigned_to_role"] = StaffRoleName.PRINCIPAL.value
        booking.approval_policy_snapshot = snap
        booking.status = to_status.value
        booking.version += 1
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=BookingEventType.FORWARDED.value,
                from_status=from_status.value,
                to_status=to_status.value,
                note=payload.note or payload.reason or "Forwarded to Principal.",
                metadata_json={"assigned_to_role": StaffRoleName.PRINCIPAL.value},
            )
        )
        if payload.note:
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=staff.user.id,
                    type=BookingEventType.NOTE_ADDED.value,
                    note=payload.note,
                )
            )
        v_label = venue.name if venue is not None else "venue"
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=None,
            booking_id=booking.id,
            event=NotificationEvent.REQUEST_RECEIVED_STAFF,
            recipient_email="principal@sjbit.edu.in",
            subject=f"Forwarded to Principal: {booking.reference} ({v_label})",
            body=payload.note or payload.reason or f"Booking {booking.reference} forwarded to Principal.",
            target_roles=[StaffRoleName.PRINCIPAL.value],
            context={"skip_escalation_sms": True},
        )
        if venue is not None:
            await pricing_bridge.dispatch_hod_alert_for_booking(
                db,
                adapters,
                redis,
                booking=booking,
                venue=venue,
                renter=renter,
                event=NotificationEvent.REQUEST_RECEIVED_STAFF,
                status_label="Forwarded to Principal",
            )

    elif payload.action == ApprovalDecision.REQUEST_CHANGES:
        to_status = BookingStatus.NEEDS_CHANGES
        fix_message = (payload.reason or payload.note or "").strip()
        assert_transition(
            TransitionContext(
                from_status=from_status,
                to_status=to_status,
                actor="staff",
                trigger=BookingTrigger.REQUEST_CHANGES,
                reason=fix_message,
            )
        )
        booking.status = to_status.value
        booking.version += 1
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=BookingEventType.CHANGES_REQUESTED.value,
                from_status=from_status.value,
                to_status=to_status.value,
                note=fix_message,
            )
        )
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=NotificationEvent.NEEDS_CHANGES,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Action required for booking {booking.reference}",
            body=f"College staff requested changes to your booking {booking.reference}: {fix_message}",
            context={"reason": fix_message},
        )
        if venue is not None:
            await pricing_bridge.dispatch_hod_alert_for_booking(
                db,
                adapters,
                redis,
                booking=booking,
                venue=venue,
                renter=renter,
                event=NotificationEvent.NEEDS_CHANGES,
                status_label="Changes Requested",
            )

    elif payload.action == ApprovalDecision.REJECT:
        to_status = BookingStatus.REJECTED
        reason_text = (payload.reason or "").strip()
        assert_transition(
            TransitionContext(
                from_status=from_status,
                to_status=to_status,
                actor="staff",
                trigger=BookingTrigger.REJECT,
                reason=reason_text,
            )
        )
        target_app = next(
            (
                a
                for a, _ in approval_rows
                if a.decision is None
                and (a.required_role == actor_decision_role or StaffRoleName.SUPER_ADMIN.value in staff.roles)
            ),
            approval_rows[0][0] if approval_rows else None,
        )
        if target_app is not None:
            target_step_snapshot = {
                "id": str(target_app.id),
                "decided_by": str(target_app.decided_by) if target_app.decided_by else None,
                "role": target_app.role,
                "decision": target_app.decision,
                "reason": target_app.reason,
                "decided_at": target_app.decided_at.isoformat() if target_app.decided_at else None,
            }
            target_app.decided_by = staff.user.id
            target_app.role = actor_decision_role
            target_app.decision = ApprovalDecision.REJECT.value
            target_app.reason = reason_text
            target_app.decided_at = now
            target_app.version += 1

        booking.status = to_status.value
        booking.version += 1
        await pricing_bridge.restock_booking_addons(db, booking.id)
        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=staff.user.id,
                type=BookingEventType.REJECTED.value,
                from_status=from_status.value,
                to_status=to_status.value,
                note=reason_text,
            )
        )
        notif_cancel_id = secrets.token_urlsafe(16)
        undo_token = secrets.token_urlsafe(24)
        undo_expires_at = now + timedelta(seconds=UNDO_GRACE_SECONDS)
        await pricing_bridge.enqueue_booking_notification(
            db,
            adapters,
            redis,
            user_id=renter.id,
            booking_id=booking.id,
            event=NotificationEvent.REJECTED,
            recipient_email=renter.email,
            recipient_phone=renter.phone,
            subject=f"Update on booking request {booking.reference}",
            body=f"Your booking request {booking.reference} was declined. Reason: {reason_text}",
            delay_seconds=UNDO_GRACE_SECONDS,
            cancel_token_id=notif_cancel_id,
            context={"reason": reason_text},
            hod_status_label="Rejected",
        )

    else:
        # APPROVE or APPROVE_WITH_CONDITIONS
        trigger = (
            BookingTrigger.APPROVE_WITH_CONDITIONS
            if payload.action == ApprovalDecision.APPROVE_WITH_CONDITIONS
            else BookingTrigger.APPROVE
        )
        conds = [c.strip() for c in payload.conditions if c.strip()]

        # Select pending approval step for this actor
        pending_for_actor = [
            a
            for a, _ in approval_rows
            if a.decision is None
            and (
                a.required_role == actor_decision_role
                or actor_decision_role in progress_before.allowed_roles_now
                or StaffRoleName.SUPER_ADMIN.value in staff.roles
            )
        ]
        # Prefer exact required_role match first
        target_app = next(
            (a for a in pending_for_actor if a.required_role == actor_decision_role),
            pending_for_actor[0] if pending_for_actor else None,
        )
        if target_app is not None:
            target_step_snapshot = {
                "id": str(target_app.id),
                "decided_by": str(target_app.decided_by) if target_app.decided_by else None,
                "role": target_app.role,
                "decision": target_app.decision,
                "reason": target_app.reason,
                "conditions": target_app.conditions,
                "decided_at": target_app.decided_at.isoformat() if target_app.decided_at else None,
            }
            target_app.decided_by = staff.user.id
            target_app.role = actor_decision_role
            target_app.decision = payload.action.value
            target_app.reason = payload.reason
            target_app.conditions = conds if conds else None
            target_app.decided_at = now
            target_app.version += 1

        if conds:
            merged_conds = list(booking.conditions or [])
            for c in conds:
                if c not in merged_conds:
                    merged_conds.append(c)
            booking.conditions = merged_conds

        # Re-evaluate progress after recording this step
        records_after = [
            policy_engine.ApprovalStepRecord(
                id=app.id,
                step_order=app.step_order,
                required_role=app.required_role,
                decided_by=app.decided_by,
                decided_by_name=staff.user.name if app.decided_by == staff.user.id else name,
                role=app.role,
                decision=app.decision,
                reason=app.reason,
                conditions=tuple(str(c) for c in (app.conditions or []))
                if isinstance(app.conditions, list)
                else (),
                decided_at=app.decided_at,
            )
            for app, name in approval_rows
        ]
        progress_after = policy_engine.evaluate_progress(
            snap,
            records_after,
            assigned_to_role=snap.get("assigned_to_role"),
        )

        if progress_after.is_satisfied:
            to_status = BookingStatus.APPROVED
            assert_transition(
                TransitionContext(
                    from_status=from_status,
                    to_status=to_status,
                    actor="staff",
                    trigger=trigger,
                    policy_satisfied=True,
                    conditions=conds,
                )
            )
            global_deadline_hrs = int(
                await settings_service.get_setting_value(
                    db, redis, "booking.payment_deadline_hours"
                )
            )
            deadline_hours = (
                payload.payment_deadline_hours
                or snap.get("payment_deadline_hours")
                or global_deadline_hrs
            )
            booking.payment_deadline = now + timedelta(hours=int(deadline_hours))
            booking.status = to_status.value
            booking.version += 1
            snap["assigned_to_role"] = None
            booking.approval_policy_snapshot = snap

            ev_type = event_type_for_transition(from_status, to_status, trigger)
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=staff.user.id,
                    type=ev_type.value,
                    from_status=from_status.value,
                    to_status=to_status.value,
                    note=payload.note or payload.reason,
                    metadata_json={"conditions": conds} if conds else {},
                )
            )

            notif_cancel_id = secrets.token_urlsafe(16)
            undo_token = secrets.token_urlsafe(24)
            undo_expires_at = now + timedelta(seconds=UNDO_GRACE_SECONDS)
            await pricing_bridge.enqueue_booking_notification(
                db,
                adapters,
                redis,
                user_id=renter.id,
                booking_id=booking.id,
                event=NotificationEvent.APPROVED_PAY_NOW,
                recipient_email=renter.email,
                recipient_phone=renter.phone,
                subject=f"Booking {booking.reference} approved — pay before deadline",
                body=(
                    f"Your booking request {booking.reference} has been approved. "
                    f"Please complete payment before {booking.payment_deadline.isoformat()}."
                ),
                delay_seconds=UNDO_GRACE_SECONDS,
                cancel_token_id=notif_cancel_id,
                hod_status_label="Approved",
            )
        else:
            to_status = BookingStatus.UNDER_REVIEW
            assert_transition(
                TransitionContext(
                    from_status=from_status,
                    to_status=to_status,
                    actor="staff",
                    trigger=trigger,
                    policy_satisfied=False,
                )
            )
            snap["assigned_to_role"] = progress_after.next_actor
            booking.approval_policy_snapshot = snap
            booking.status = to_status.value
            booking.version += 1
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=staff.user.id,
                    type=BookingEventType.APPROVED.value
                    if payload.action == ApprovalDecision.APPROVE
                    else BookingEventType.APPROVED_WITH_CONDITIONS.value,
                    from_status=from_status.value,
                    to_status=to_status.value,
                    note=payload.note
                    or f"Step approved by {actor_decision_role}; awaiting {progress_after.next_actor}.",
                    metadata_json={
                        "step_completed_by_role": actor_decision_role,
                        "next_actor": progress_after.next_actor,
                        "partial": True,
                    },
                )
            )
            await pricing_bridge.enqueue_booking_notification(
                db,
                adapters,
                redis,
                user_id=None,
                booking_id=booking.id,
                event=NotificationEvent.REQUEST_RECEIVED_STAFF,
                recipient_email=None,
                subject=f"Step approved for {booking.reference} — awaiting {progress_after.next_actor or 'next reviewer'}",
                body=(
                    f"Step approved by {actor_decision_role}; "
                    f"awaiting {progress_after.next_actor or 'next reviewer'}."
                ),
                target_roles=[progress_after.next_actor] if progress_after.next_actor else None,
            )
            undo_token = secrets.token_urlsafe(24)
            undo_expires_at = now + timedelta(seconds=UNDO_GRACE_SECONDS)

        if payload.note:
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=staff.user.id,
                    type=BookingEventType.NOTE_ADDED.value,
                    note=payload.note,
                )
            )

    await audit_service.log(
        db,
        staff.user,
        f"booking.decision.{payload.action.value}",
        "booking",
        booking.id,
        before={"status": from_status.value, "version": payload.expected_version},
        after={
            "status": booking.status,
            "version": booking.version,
            "action": payload.action.value,
            "role": actor_decision_role,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()

    if undo_token is not None:
        undo_payload = json.dumps(
            {
                "booking_id": str(booking.id),
                "actor_id": str(staff.user.id),
                "action": payload.action.value,
                "previous_status": from_status.value,
                "previous_snapshot": prev_snapshot,
                "previous_conditions": prev_conditions,
                "previous_deadline": prev_deadline.isoformat() if prev_deadline else None,
                "step_snapshot": target_step_snapshot,
                "notif_cancel_id": notif_cancel_id,
            }
        )
        await redis.set(f"{UNDO_KEY_PREFIX}{undo_token}", undo_payload, ex=UNDO_GRACE_SECONDS)
        if notif_cancel_id:
            await _enqueue_delayed_arq_notification(
                notif_cancel_id,
                db=db,
                redis=redis,
                adapters=adapters,
            )

    final_progress = await _load_approval_progress_for_booking(db, booking)
    await event_bus.publish(
        DomainEvent(
            name="booking.decided",
            payload={
                "booking_id": str(booking.id),
                "reference": booking.reference,
                "action": payload.action.value,
                "status": booking.status,
                "next_actor": final_progress.next_actor,
            },
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return BookingDecisionResponse(
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        version=booking.version,
        next_actor=final_progress.next_actor,
        assigned_to_role=final_progress.assigned_to_role,
        payment_deadline=booking.payment_deadline,
        conditions=[str(c) for c in (booking.conditions or [])],
        approval_progress=_progress_to_schema(final_progress),
        undo_token=undo_token,
        undo_expires_at=undo_expires_at,
    )


async def undo_decision(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    undo_token: str,
    ip: str | None = None,
    request_id: str | None = None,
) -> BookingDecisionResponse:
    """Undo a reversible decision within the 6-second grace window."""
    raw = await redis.getdel(f"{UNDO_KEY_PREFIX}{undo_token}")
    if raw is None:
        raise AppError(
            ErrorCode.CONFLICT,
            "Undo window has expired or token is invalid.",
            status_code=status.HTTP_409_CONFLICT,
        )
    data = json.loads(raw)
    if str(data["booking_id"]) != str(booking_id):
        raise AppError(
            ErrorCode.CONFLICT,
            "Undo token does not match this booking.",
            status_code=status.HTTP_409_CONFLICT,
        )
    if (
        str(data["actor_id"]) != str(staff.user.id)
        and StaffRoleName.PRINCIPAL.value not in staff.roles
        and StaffRoleName.SUPER_ADMIN.value not in staff.roles
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Only the deciding staff member or Principal may undo this decision.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    notif_cancel_id = data.get("notif_cancel_id")
    if notif_cancel_id:
        delivered = await redis.get(f"{pricing_bridge.NOTIF_DELIVERED_PREFIX}{notif_cancel_id}")
        if delivered:
            raise AppError(
                ErrorCode.CONFLICT,
                "Cannot undo after notification has been delivered.",
                status_code=status.HTTP_409_CONFLICT,
            )
        await redis.set(f"{pricing_bridge.NOTIF_CANCELLED_PREFIX}{notif_cancel_id}", "1", ex=120)

    booking = await repository.get_booking_for_update(db, booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)

    has_payment = (
        await db.execute(select(Payment.id).where(Payment.booking_id == booking.id).limit(1))
    ).scalar_one_or_none()
    if has_payment is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            "Cannot undo decision after payment has been initiated.",
            status_code=status.HTTP_409_CONFLICT,
        )

    previous_status = BookingStatus(str(data["previous_status"]))
    current_status = BookingStatus(booking.status)
    assert_transition(
        TransitionContext(
            from_status=current_status,
            to_status=previous_status,
            actor="staff",
            trigger=BookingTrigger.UNDO,
            undo_valid=True,
        )
    )

    # If undoing a rejection, re-verify slot availability and re-lock add-on stock
    if current_status == BookingStatus.REJECTED:
        venue = await avail_repo.get_venue(db, booking.venue_id, include_hidden=True)
        if venue is not None:
            await avail_service.validate_booking_slot(
                db,
                redis,
                venue=venue,
                starts_at=booking.starts_at,
                ends_at=booking.ends_at,
                exclude_booking_id=booking.id,
                enforce_lead_and_window=False,
                enforce_holds=False,
            )
        # Re-decrement add-on stock
        addons = await repository.list_booking_addons(db, booking.id)
        if addons:
            user = (await db.execute(select(User).where(User.id == booking.user_id))).scalar_one()
            if venue is not None:
                await pricing_bridge.calculate_quote_and_lock_addons(
                    db,
                    redis,
                    venue=venue,
                    renter_type=booking.renter_type,
                    user=user,
                    starts_at=booking.starts_at,
                    ends_at=booking.ends_at,
                    addons_req=[
                        pricing_bridge.AddonSelection(addon_id=a.addon_id, qty=a.qty)
                        for a in addons
                    ],
                    lock_and_decrement_stock=True,
                )

    step_snap = data.get("step_snapshot")
    if isinstance(step_snap, dict) and step_snap.get("id"):
        step_row = (
            await db.execute(select(Approval).where(Approval.id == uuid.UUID(step_snap["id"])))
        ).scalar_one_or_none()
        if step_row is not None:
            step_row.decided_by = (
                uuid.UUID(step_snap["decided_by"]) if step_snap.get("decided_by") else None
            )
            step_row.role = step_snap.get("role")
            step_row.decision = step_snap.get("decision")
            step_row.reason = step_snap.get("reason")
            step_row.conditions = step_snap.get("conditions")
            step_row.decided_at = (
                datetime.fromisoformat(step_snap["decided_at"])
                if step_snap.get("decided_at")
                else None
            )
            step_row.version += 1

    if notif_cancel_id:
        queued_logs = list(
            (
                await db.execute(
                    select(NotificationLog).where(
                        NotificationLog.booking_id == booking.id,
                        NotificationLog.provider_message_id == f"undo:{notif_cancel_id}",
                        NotificationLog.status == NotificationDeliveryStatus.QUEUED.value,
                    )
                )
            )
            .scalars()
            .all()
        )
        for log_row in queued_logs:
            log_row.status = NotificationDeliveryStatus.SKIPPED.value
            log_row.error_message = "Cancelled by staff undo within grace window."

    booking.status = previous_status.value
    booking.approval_policy_snapshot = data.get("previous_snapshot")
    booking.conditions = data.get("previous_conditions", [])
    booking.payment_deadline = (
        datetime.fromisoformat(data["previous_deadline"])
        if data.get("previous_deadline")
        else None
    )
    booking.version += 1

    db.add(
        BookingEvent(
            booking_id=booking.id,
            actor_id=staff.user.id,
            type=BookingEventType.NOTE_ADDED.value,
            from_status=current_status.value,
            to_status=previous_status.value,
            note=f"Decision ({data.get('action')}) undone within 6-second grace window.",
            metadata_json={"undo": True},
        )
    )
    await audit_service.log(
        db,
        staff.user,
        "booking.decision.undo",
        "booking",
        booking.id,
        before={"status": current_status.value},
        after={"status": booking.status, "version": booking.version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()

    progress = await _load_approval_progress_for_booking(db, booking)
    await event_bus.publish(
        DomainEvent(
            name="booking.decision_undone",
            payload={"booking_id": str(booking.id), "status": booking.status},
            actor_id=staff.user.id,
            publish_realtime=True,
        )
    )
    return BookingDecisionResponse(
        booking_id=booking.id,
        reference=booking.reference,
        status=booking.status,
        version=booking.version,
        next_actor=progress.next_actor,
        assigned_to_role=progress.assigned_to_role,
        payment_deadline=booking.payment_deadline,
        conditions=[str(c) for c in (booking.conditions or [])],
        approval_progress=_progress_to_schema(progress),
    )


async def add_booking_note(
    db: AsyncSession,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    note: str,
    ip: str | None = None,
    request_id: str | None = None,
) -> StaffBookingEventRead:
    booking = (await db.execute(select(Booking).where(Booking.id == booking_id))).scalar_one_or_none()
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)

    cleaned = note.strip()
    ev = BookingEvent(
        booking_id=booking.id,
        actor_id=staff.user.id,
        type=BookingEventType.NOTE_ADDED.value,
        note=cleaned,
    )
    db.add(ev)
    existing_notes = (booking.internal_notes or "").strip()
    booking.internal_notes = f"{existing_notes}\n{cleaned}".strip() if existing_notes else cleaned
    await db.flush()
    await audit_service.log(
        db,
        staff.user,
        "booking.note_add",
        "booking",
        booking.id,
        after={"note": cleaned},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return StaffBookingEventRead(
        id=ev.id,
        actor_id=staff.user.id,
        actor_name=staff.user.name,
        type=ev.type,
        from_status=ev.from_status,
        to_status=ev.to_status,
        note=ev.note,
        metadata=ev.metadata_json,
        created_at=ev.created_at,
    )


async def log_booking_call(
    db: AsyncSession,
    *,
    staff: StaffContext,
    booking_id: uuid.UUID,
    outcome: str,
    notes: str | None = None,
    duration_minutes: int | None = None,
    contact_phone: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> StaffBookingEventRead:
    booking = (await db.execute(select(Booking).where(Booking.id == booking_id))).scalar_one_or_none()
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    staff.assert_venue_access(booking.venue_id)

    meta = {
        "outcome": outcome.strip(),
        "duration_minutes": duration_minutes,
        "contact_phone": contact_phone,
    }
    ev = BookingEvent(
        booking_id=booking.id,
        actor_id=staff.user.id,
        type=BookingEventType.CALL_LOGGED.value,
        note=notes.strip() if notes else outcome.strip(),
        metadata_json=meta,
    )
    db.add(ev)
    await db.flush()
    await audit_service.log(
        db,
        staff.user,
        "booking.call_log",
        "booking",
        booking.id,
        after=meta,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return StaffBookingEventRead(
        id=ev.id,
        actor_id=staff.user.id,
        actor_name=staff.user.name,
        type=ev.type,
        from_status=ev.from_status,
        to_status=ev.to_status,
        note=ev.note,
        metadata=ev.metadata_json,
        created_at=ev.created_at,
    )


async def bulk_decide_bookings(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    payload: BulkDecisionRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> BulkDecisionResponse:
    """Process routine non-escalated booking decisions with partial-success reporting."""
    results: list[BulkDecisionItemResult] = []
    succeeded = 0
    failed = 0

    for item in payload.items:
        booking = (
            await db.execute(select(Booking).where(Booking.id == item.booking_id))
        ).scalar_one_or_none()
        if booking is None:
            failed += 1
            results.append(
                BulkDecisionItemResult(
                    booking_id=item.booking_id,
                    ok=False,
                    error_code=ErrorCode.NOT_FOUND.value,
                    message="Booking not found.",
                )
            )
            continue

        if booking.needs_principal:
            failed += 1
            results.append(
                BulkDecisionItemResult(
                    booking_id=item.booking_id,
                    ok=False,
                    error_code=ErrorCode.APPROVAL_STEP_NOT_ALLOWED.value,
                    message="Escalated requests requiring Principal cannot be bulk-decided.",
                )
            )
            continue

        try:
            res = await decide_booking(
                db,
                redis,
                adapters,
                staff=staff,
                booking_id=item.booking_id,
                payload=BookingDecisionRequest(
                    action=ApprovalDecision(payload.action),
                    reason=payload.reason,
                    payment_deadline_hours=payload.payment_deadline_hours,
                    expected_version=item.expected_version,
                ),
                ip=ip,
                request_id=request_id,
            )
            succeeded += 1
            results.append(
                BulkDecisionItemResult(
                    booking_id=item.booking_id,
                    ok=True,
                    status=res.status,
                    version=res.version,
                )
            )
        except AppError as exc:
            await db.rollback()
            failed += 1
            results.append(
                BulkDecisionItemResult(
                    booking_id=item.booking_id,
                    ok=False,
                    error_code=exc.code,
                    message=exc.message,
                )
            )

    return BulkDecisionResponse(succeeded=succeeded, failed=failed, results=results)
