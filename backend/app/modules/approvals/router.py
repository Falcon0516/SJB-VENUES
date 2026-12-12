"""FastAPI routers for escalation rules, approval policies, staff queue, saved views, and decisions."""

import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.pagination import CursorPage, PaginationParams
from app.core.redis import get_redis
from app.modules.approvals import service
from app.modules.approvals.schemas import (
    ApprovalPolicyCreate,
    ApprovalPolicyRead,
    ApprovalPolicyUpdate,
    BookingCallLogRequest,
    BookingDecisionRequest,
    BookingDecisionResponse,
    BookingNoteRequest,
    BulkDecisionRequest,
    BulkDecisionResponse,
    EscalationRuleCreate,
    EscalationRuleRead,
    EscalationRuleUpdate,
    EscalationTestRequest,
    EscalationTestResponse,
    SavedViewCreate,
    SavedViewRead,
    StaffBookingDetailRead,
    StaffBookingEventRead,
    StaffBookingSummaryRead,
    UndoDecisionRequest,
)
from app.modules.rbac.deps import StaffContext, require_permission

admin_escalation_router = APIRouter(prefix="/admin/escalation-rules", tags=["Escalation Rules"])
admin_policies_router = APIRouter(prefix="/admin/approval-policies", tags=["Approval Policies"])
staff_router = APIRouter(prefix="/staff", tags=["Staff Approvals & Queue"])


# --- Admin Escalation Rules ---


@admin_escalation_router.get("", response_model=list[EscalationRuleRead])
async def list_escalation_rules(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_ESCALATION)),
    db: AsyncSession = Depends(get_db),
) -> list[EscalationRuleRead]:
    return await service.list_escalation_rules(db)


@admin_escalation_router.post(
    "", response_model=EscalationRuleRead, status_code=status.HTTP_201_CREATED
)
async def create_escalation_rule(
    payload: EscalationRuleCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_ESCALATION)),
    db: AsyncSession = Depends(get_db),
) -> EscalationRuleRead:
    return await service.create_escalation_rule(
        db,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_escalation_router.patch("/{rule_id}", response_model=EscalationRuleRead)
async def update_escalation_rule(
    rule_id: uuid.UUID,
    payload: EscalationRuleUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_ESCALATION)),
    db: AsyncSession = Depends(get_db),
) -> EscalationRuleRead:
    return await service.update_escalation_rule(
        db,
        staff=staff,
        rule_id=rule_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_escalation_router.delete("/{rule_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_escalation_rule(
    rule_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_ESCALATION)),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.delete_escalation_rule(
        db,
        staff=staff,
        rule_id=rule_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_escalation_router.post("/test", response_model=EscalationTestResponse)
async def test_escalation_rules(
    payload: EscalationTestRequest,
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_ESCALATION)),
    db: AsyncSession = Depends(get_db),
) -> EscalationTestResponse:
    """Evaluate active escalation rules against a hypothetical booking scenario."""
    return await service.test_escalation_rules(db, payload=payload)


# --- Admin Approval Policies ---


@admin_policies_router.get("", response_model=list[ApprovalPolicyRead])
async def list_approval_policies(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_APPROVAL_WORKFLOWS)),
    db: AsyncSession = Depends(get_db),
) -> list[ApprovalPolicyRead]:
    return await service.list_approval_policies(db)


@admin_policies_router.post(
    "", response_model=ApprovalPolicyRead, status_code=status.HTTP_201_CREATED
)
async def create_approval_policy(
    payload: ApprovalPolicyCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_APPROVAL_WORKFLOWS)),
    db: AsyncSession = Depends(get_db),
) -> ApprovalPolicyRead:
    return await service.create_approval_policy(
        db,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_policies_router.patch("/{policy_id}", response_model=ApprovalPolicyRead)
async def update_approval_policy(
    policy_id: uuid.UUID,
    payload: ApprovalPolicyUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_APPROVAL_WORKFLOWS)),
    db: AsyncSession = Depends(get_db),
) -> ApprovalPolicyRead:
    return await service.update_approval_policy(
        db,
        staff=staff,
        policy_id=policy_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_policies_router.delete("/{policy_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_approval_policy(
    policy_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_APPROVAL_WORKFLOWS)),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.delete_approval_policy(
        db,
        staff=staff,
        policy_id=policy_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


# --- Staff Saved Views & Queue ---


@staff_router.get("/saved-views", response_model=list[SavedViewRead])
async def list_saved_views(
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> list[SavedViewRead]:
    return await service.list_saved_views(db, staff=staff)


@staff_router.post("/saved-views", response_model=SavedViewRead, status_code=status.HTTP_201_CREATED)
async def create_saved_view(
    payload: SavedViewCreate,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> SavedViewRead:
    return await service.create_saved_view(db, staff=staff, payload=payload)


@staff_router.delete("/saved-views/{view_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_saved_view(
    view_id: str,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.delete_saved_view(db, staff=staff, view_id=view_id)


@staff_router.get("/bookings", response_model=CursorPage[StaffBookingSummaryRead])
async def list_staff_bookings(
    status_filter: str | None = Query(default=None, alias="status"),
    venue: uuid.UUID | None = Query(default=None),
    date_from: datetime | None = Query(default=None),
    date_to: datetime | None = Query(default=None),
    renter_type: str | None = Query(default=None),
    needs_principal: bool | None = Query(default=None),
    min_amount: int | None = Query(default=None, ge=0),
    q: str | None = Query(default=None),
    sort: str = Query(default="created_desc"),
    pagination: PaginationParams = Depends(),
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[StaffBookingSummaryRead]:
    statuses = (
        [s.strip() for s in status_filter.split(",") if s.strip()] if status_filter else None
    )
    return await service.list_staff_bookings(
        db,
        staff=staff,
        statuses=statuses,
        venue_id=venue,
        date_from=date_from,
        date_to=date_to,
        renter_type=renter_type,
        needs_principal=needs_principal,
        min_amount=min_amount,
        q=q,
        sort=sort,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@staff_router.post("/bookings/bulk-decision", response_model=BulkDecisionResponse)
async def bulk_decide_bookings(
    payload: BulkDecisionRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_APPROVE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BulkDecisionResponse:
    return await service.bulk_decide_bookings(
        db,
        redis,
        adapters,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.get("/bookings/{booking_id}", response_model=StaffBookingDetailRead)
async def get_staff_booking_detail(
    booking_id: uuid.UUID,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> StaffBookingDetailRead:
    return await service.get_staff_booking_detail(
        db, redis, adapters, staff=staff, booking_id=booking_id, settings=settings
    )


@staff_router.post("/bookings/{booking_id}/review", response_model=BookingDecisionResponse)
async def open_booking_for_review(
    booking_id: uuid.UUID,
    request: Request,
    expected_version: int = Query(default=1, ge=1),
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_APPROVE)),
    db: AsyncSession = Depends(get_db),
) -> BookingDecisionResponse:
    return await service.open_booking_for_review(
        db,
        staff=staff,
        booking_id=booking_id,
        expected_version=expected_version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post("/bookings/{booking_id}/decision", response_model=BookingDecisionResponse)
async def decide_booking(
    booking_id: uuid.UUID,
    payload: BookingDecisionRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_APPROVE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BookingDecisionResponse:
    return await service.decide_booking(
        db,
        redis,
        adapters,
        staff=staff,
        booking_id=booking_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post("/bookings/{booking_id}/decision/undo", response_model=BookingDecisionResponse)
async def undo_booking_decision(
    booking_id: uuid.UUID,
    payload: UndoDecisionRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_APPROVE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> BookingDecisionResponse:
    return await service.undo_decision(
        db,
        redis,
        staff=staff,
        booking_id=booking_id,
        undo_token=payload.undo_token,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post(
    "/bookings/{booking_id}/notes",
    response_model=StaffBookingEventRead,
    status_code=status.HTTP_201_CREATED,
)
async def add_booking_note(
    booking_id: uuid.UUID,
    payload: BookingNoteRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> StaffBookingEventRead:
    return await service.add_booking_note(
        db,
        staff=staff,
        booking_id=booking_id,
        note=payload.note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post(
    "/bookings/{booking_id}/call-log",
    response_model=StaffBookingEventRead,
    status_code=status.HTTP_201_CREATED,
)
async def log_booking_call(
    booking_id: uuid.UUID,
    payload: BookingCallLogRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> StaffBookingEventRead:
    return await service.log_booking_call(
        db,
        staff=staff,
        booking_id=booking_id,
        outcome=payload.outcome,
        notes=payload.notes,
        duration_minutes=payload.duration_minutes,
        contact_phone=payload.contact_phone,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
