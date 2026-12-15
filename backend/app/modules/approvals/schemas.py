"""Pydantic v2 schemas for approval policies, escalation rules, staff queue, checks, and decisions."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import (
    ApprovalDecision,
    ApprovalPolicyMode,
    EscalationField,
    EscalationMatchMode,
    EscalationOperator,
)


class EscalationConditionSchema(BaseModel):
    field: EscalationField
    op: EscalationOperator
    value: Any

    @model_validator(mode="after")
    def validate_operator_value(self) -> "EscalationConditionSchema":
        if self.op in {EscalationOperator.IN, EscalationOperator.NOT_IN} and (
            not isinstance(self.value, list) or len(self.value) == 0
        ):
            raise ValueError(f"Operator '{self.op.value}' requires a non-empty list value.")
        elif self.op == EscalationOperator.BETWEEN and (
            not isinstance(self.value, list) or len(self.value) != 2
        ):
            raise ValueError("Operator 'between' requires a 2-element [min, max] list.")
        return self


class EscalationEffectSchema(BaseModel):
    requires_role: str = Field(default="principal", min_length=1, max_length=64)
    block_admin_only: bool = True
    force_policy_id: uuid.UUID | None = None


class EscalationRuleCreate(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    match: EscalationMatchMode = EscalationMatchMode.ALL
    conditions: list[EscalationConditionSchema] = Field(min_length=1)
    effect: EscalationEffectSchema = Field(default_factory=EscalationEffectSchema)
    priority: int = Field(default=100, ge=1, le=10000)
    is_active: bool = True


class EscalationRuleUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=200)
    match: EscalationMatchMode | None = None
    conditions: list[EscalationConditionSchema] | None = Field(default=None, min_length=1)
    effect: EscalationEffectSchema | None = None
    priority: int | None = Field(default=None, ge=1, le=10000)
    is_active: bool | None = None


class EscalationRuleRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    match: str
    conditions: list[dict[str, Any]]
    effect: dict[str, Any]
    priority: int
    is_active: bool
    version: int
    summary: str
    created_at: datetime
    updated_at: datetime


class EscalationTestRequest(BaseModel):
    venue_id: uuid.UUID | None = None
    venue_tags: list[str] = Field(default_factory=list)
    renter_type: str = "external_individual"
    attendees: int = Field(default=50, ge=0)
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    duration_hours: float | None = Field(default=None, ge=0.0)
    duration_days: float | None = Field(default=None, ge=0.0)
    total_paise: int = Field(default=0, ge=0)
    addons_total_paise: int = Field(default=0, ge=0)
    days_ahead: float | None = None
    is_weekend: bool | None = None
    event_type: str | None = None
    base_policy_id: uuid.UUID | None = None


class EscalationMatchRead(BaseModel):
    rule_id: str
    rule_name: str
    priority: int
    effect: dict[str, Any]
    explanation: str


class EscalationTestResponse(BaseModel):
    needs_principal: bool
    block_admin_only: bool
    forced_policy_id: uuid.UUID | None = None
    resulting_policy_id: uuid.UUID | None = None
    resulting_policy_name: str | None = None
    matched_rules: list[EscalationMatchRead]
    plain_language_outcome: str


class ApprovalPolicyStepSchema(BaseModel):
    order: int = Field(ge=1, le=20)
    role: str = Field(min_length=1, max_length=64)


class ApprovalPolicyCreate(BaseModel):
    name: str = Field(min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    mode: ApprovalPolicyMode
    steps: list[ApprovalPolicyStepSchema] = Field(min_length=1)
    reject_by_any: bool = True
    sla_hours: int = Field(default=48, ge=1, le=720)
    auto_expire_hours: int = Field(default=120, ge=1, le=2160)
    payment_deadline_hours: int = Field(default=24, ge=1, le=336)
    is_default: bool = False
    is_active: bool = True


class ApprovalPolicyUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    mode: ApprovalPolicyMode | None = None
    steps: list[ApprovalPolicyStepSchema] | None = Field(default=None, min_length=1)
    reject_by_any: bool | None = None
    sla_hours: int | None = Field(default=None, ge=1, le=720)
    auto_expire_hours: int | None = Field(default=None, ge=1, le=2160)
    payment_deadline_hours: int | None = Field(default=None, ge=1, le=336)
    is_default: bool | None = None
    is_active: bool | None = None


class ApprovalPolicyRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    description: str | None = None
    mode: str
    steps: list[dict[str, Any]]
    reject_by_any: bool
    sla_hours: int
    auto_expire_hours: int
    payment_deadline_hours: int
    is_default: bool
    is_active: bool
    created_at: datetime
    updated_at: datetime


class ApprovalStepProgressRead(BaseModel):
    id: uuid.UUID | None = None
    step_order: int
    required_role: str
    status: Literal["pending", "approved", "rejected", "skipped"]
    decided_by: uuid.UUID | None = None
    decided_by_name: str | None = None
    role: str | None = None
    decision: str | None = None
    reason: str | None = None
    conditions: list[str] = Field(default_factory=list)
    decided_at: datetime | None = None


class ApprovalProgressRead(BaseModel):
    policy_id: uuid.UUID | None = None
    policy_name: str
    mode: str
    total_steps: int
    completed_steps: int
    steps: list[ApprovalStepProgressRead]
    allowed_roles_now: list[str]
    assigned_to_role: str | None = None
    block_admin_only: bool = False
    is_satisfied: bool
    is_rejected: bool
    next_actor: str | None = None
    summary_text: str


class AutomaticCheckRead(BaseModel):
    key: str
    status: Literal["pass", "warn", "fail"]
    title: str
    explanation: str
    detail: dict[str, Any] = Field(default_factory=dict)


class BookingDecisionRequest(BaseModel):
    action: ApprovalDecision
    reason: str | None = Field(default=None, max_length=2000)
    conditions: list[str] = Field(default_factory=list)
    payment_deadline_hours: int | None = Field(default=None, ge=1, le=336)
    note: str | None = Field(default=None, max_length=2000)
    expected_version: int = Field(ge=1)


class BookingDecisionResponse(BaseModel):
    booking_id: uuid.UUID
    reference: str
    status: str
    version: int
    next_actor: str | None = None
    assigned_to_role: str | None = None
    payment_deadline: datetime | None = None
    conditions: list[str] = Field(default_factory=list)
    approval_progress: ApprovalProgressRead
    undo_token: str | None = None
    undo_expires_at: datetime | None = None


class UndoDecisionRequest(BaseModel):
    undo_token: str = Field(min_length=8, max_length=256)


class BookingNoteRequest(BaseModel):
    note: str = Field(min_length=1, max_length=2000)


class BookingCallLogRequest(BaseModel):
    outcome: str = Field(min_length=1, max_length=120)
    notes: str | None = Field(default=None, max_length=2000)
    duration_minutes: int | None = Field(default=None, ge=0, le=600)
    contact_phone: str | None = Field(default=None, max_length=32)


class BulkDecisionItem(BaseModel):
    booking_id: uuid.UUID
    expected_version: int = Field(ge=1)


class BulkDecisionRequest(BaseModel):
    items: list[BulkDecisionItem] = Field(min_length=1, max_length=50)
    action: Literal["approve", "reject"]
    reason: str | None = Field(default=None, max_length=2000)
    payment_deadline_hours: int | None = Field(default=None, ge=1, le=336)


class BulkDecisionItemResult(BaseModel):
    booking_id: uuid.UUID
    ok: bool
    status: str | None = None
    version: int | None = None
    error_code: str | None = None
    message: str | None = None


class BulkDecisionResponse(BaseModel):
    succeeded: int
    failed: int
    results: list[BulkDecisionItemResult]


class SLAInfoRead(BaseModel):
    waiting_hours: float
    sla_hours: int
    is_breached: bool
    label: str


class StaffBookingSummaryRead(BaseModel):
    id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    user_id: uuid.UUID
    renter_name: str
    renter_type: str
    organisation: str | None = None
    starts_at: datetime
    ends_at: datetime
    status: str
    version: int
    total_paise: int
    attendees: int
    needs_principal: bool
    assigned_to_role: str | None = None
    event_title: str | None = None
    purpose: str | None = None
    event_type: str | None = None
    ai_summary: str | None = None
    ai_keyword: str | None = None
    submitted_at: datetime | None = None
    created_at: datetime
    sla: SLAInfoRead


class StaffBookingEventRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    actor_id: uuid.UUID | None = None
    actor_name: str | None = None
    type: str
    from_status: str | None = None
    to_status: str | None = None
    note: str | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class StaffBookingDocumentRead(BaseModel):
    id: uuid.UUID
    kind: str
    filename: str
    mime: str
    size: int
    status: str
    preview_url: str
    presigned_url: str | None = None


class RenterSummaryRead(BaseModel):
    id: uuid.UUID
    name: str
    email: str | None = None
    phone: str | None = None
    renter_type: str | None = None
    is_verified: bool
    is_blocked: bool
    organisation: str | None = None
    profession: str | None = None
    gstin: str | None = None


class RenterHistoryRead(BaseModel):
    total_bookings: int
    completed_bookings: int
    cancelled_bookings: int
    rejected_bookings: int


class StaffBookingDetailRead(BaseModel):
    id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    venue_capacity: int
    renter: RenterSummaryRead
    renter_type: str
    starts_at: datetime
    ends_at: datetime
    buffer_minutes: int
    status: str
    version: int
    total_paise: int
    price_snapshot: dict[str, Any]
    event_details: dict[str, Any]
    event_title: str | None = None
    organisation: str | None = None
    purpose: str | None = None
    event_type: str | None = None
    ai_summary: str | None = None
    ai_keyword: str | None = None
    attendees: int
    needs_principal: bool
    assigned_to_role: str | None = None
    escalation_reasons: list[str]
    escalation_matches: list[dict[str, Any]]
    approval_progress: ApprovalProgressRead
    automatic_checks: list[AutomaticCheckRead]
    conditions: list[str]
    conditions_acknowledged_at: datetime | None = None
    payment_deadline: datetime | None = None
    hold_expires_at: datetime | None = None
    addons: list[dict[str, Any]]
    documents: list[StaffBookingDocumentRead]
    renter_history: RenterHistoryRead
    timeline: list[StaffBookingEventRead]
    notes: list[StaffBookingEventRead]
    call_logs: list[StaffBookingEventRead]
    sla: SLAInfoRead
    submitted_at: datetime | None = None
    confirmed_at: datetime | None = None
    created_at: datetime


class SavedViewCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    filters: dict[str, Any] = Field(default_factory=dict)


class SavedViewRead(BaseModel):
    id: str
    name: str
    filters: dict[str, Any]
    created_at: datetime
