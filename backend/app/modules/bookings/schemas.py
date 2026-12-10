"""Pydantic v2 schemas for bookings, cancel/reschedule, passes, priority reservations, and overrides."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator


class AddonSelectionSchema(BaseModel):
    addon_id: uuid.UUID
    qty: int = Field(ge=1, le=10000)


class BookingCreateRequest(BaseModel):
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    attendees: int = Field(default=1, ge=1, le=100000)
    event_details: dict[str, Any] = Field(default_factory=dict)
    addons: list[AddonSelectionSchema] = Field(default_factory=list)
    document_ids: list[uuid.UUID] = Field(default_factory=list)
    quote_hash: str | None = Field(default=None, max_length=128)
    save_as_draft: bool = False

    @model_validator(mode="after")
    def validate_dates(self) -> "BookingCreateRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class BookingUpdateRequest(BaseModel):
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    attendees: int | None = Field(default=None, ge=1, le=100000)
    event_details: dict[str, Any] | None = None
    addons: list[AddonSelectionSchema] | None = None
    document_ids: list[uuid.UUID] | None = None
    expected_version: int | None = Field(default=None, ge=1)


class BookingSubmitRequest(BaseModel):
    quote_hash: str | None = Field(default=None, max_length=128)
    expected_version: int | None = Field(default=None, ge=1)


class BookingCancelRequest(BaseModel):
    reason: str | None = Field(default=None, max_length=1000)
    expected_version: int | None = Field(default=None, ge=1)


class CancelPreviewResponse(BaseModel):
    booking_id: uuid.UUID
    reference: str
    hours_before_start: float
    refund_percent: int
    paid_paise: int
    eligible_base_paise: int
    non_refundable_fees_paise: int
    fee_refund_paise: int
    deposit_refund_paise: int
    total_refund_paise: int
    currency: str = "INR"


class BookingCancelResponse(BaseModel):
    booking_id: uuid.UUID
    reference: str
    status: str
    version: int
    refund_paise: int
    deposit_refund_paise: int
    refund_id: uuid.UUID | None = None


class BookingRescheduleRequest(BaseModel):
    starts_at: datetime
    ends_at: datetime
    reason: str | None = Field(default=None, max_length=1000)
    expected_version: int | None = Field(default=None, ge=1)

    @model_validator(mode="after")
    def validate_dates(self) -> "BookingRescheduleRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class BookingRescheduleResponse(BaseModel):
    booking_id: uuid.UUID
    reference: str
    status: str
    version: int
    starts_at: datetime
    ends_at: datetime
    old_total_paise: int
    new_total_paise: int
    reschedule_fee_paise: int
    price_diff_paise: int
    additional_payment_due_paise: int
    refund_issued_paise: int
    refund_id: uuid.UUID | None = None
    price_snapshot: dict[str, Any]


class CallbackRequestCreate(BaseModel):
    name: str | None = Field(default=None, max_length=200)
    phone: str | None = Field(default=None, max_length=32)
    preferred_slot: str | None = Field(default=None, max_length=120)
    notes: str | None = Field(default=None, max_length=1000)


class CallbackRequestRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    booking_id: uuid.UUID | None = None
    name: str
    phone: str
    preferred_slot: str | None = None
    notes: str | None = None
    status: str
    created_at: datetime


class BookingAddonRead(BaseModel):
    addon_id: uuid.UUID
    name: str
    unit: str
    qty: int
    unit_price_paise: int
    total_paise: int


class BookingTimelineEventRead(BaseModel):
    id: uuid.UUID
    type: str
    from_status: str | None = None
    to_status: str | None = None
    note: str | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class RenterBookingSummaryRead(BaseModel):
    id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    venue_slug: str
    starts_at: datetime
    ends_at: datetime
    status: str
    version: int
    total_paise: int
    attendees: int
    needs_principal: bool
    event_title: str | None = None
    hold_expires_at: datetime | None = None
    payment_deadline: datetime | None = None
    created_at: datetime


class RenterBookingDetailRead(BaseModel):
    id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    venue_slug: str
    venue_location: str
    booking_mode: str
    renter_type: str
    starts_at: datetime
    ends_at: datetime
    buffer_minutes: int
    status: str
    version: int
    total_paise: int
    price_snapshot: dict[str, Any]
    event_details: dict[str, Any]
    attendees: int
    addons: list[BookingAddonRead]
    conditions: list[str]
    conditions_acknowledged_at: datetime | None = None
    callback_requested: bool
    reschedule_count: int
    hold_expires_at: datetime | None = None
    payment_deadline: datetime | None = None
    submitted_at: datetime | None = None
    confirmed_at: datetime | None = None
    cancelled_at: datetime | None = None
    cancellation_reason: str | None = None
    deposit: dict[str, Any] | None = None
    invoice_url: str | None = None
    qr_token: str | None = None
    approval_summary: str | None = None
    timeline: list[BookingTimelineEventRead]
    created_at: datetime


class BookingPassRead(BaseModel):
    token: str
    qr_payload: str
    booking_id: uuid.UUID
    reference: str
    venue_id: uuid.UUID
    venue_name: str
    renter_name: str
    starts_at: datetime
    ends_at: datetime
    attendees: int
    status: str


class PassVerifyResponse(BaseModel):
    valid: bool
    booking_id: uuid.UUID | None = None
    reference: str | None = None
    status: str | None = None
    venue_id: uuid.UUID | None = None
    venue_name: str | None = None
    renter_name: str | None = None
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    attendees: int | None = None
    reason: str | None = None


class InternalBookingCreateRequest(BaseModel):
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    title: str = Field(min_length=2, max_length=200)
    attendees: int = Field(default=0, ge=0, le=100000)
    event_details: dict[str, Any] = Field(default_factory=dict)
    internal_notes: str | None = Field(default=None, max_length=2000)

    @model_validator(mode="after")
    def validate_dates(self) -> "InternalBookingCreateRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class PriorityReservationCreateRequest(BaseModel):
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    title: str = Field(min_length=2, max_length=200)
    notes: str | None = Field(default=None, max_length=2000)

    @model_validator(mode="after")
    def validate_dates(self) -> "PriorityReservationCreateRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class AffectedBookingRead(BaseModel):
    booking_id: uuid.UUID
    reference: str
    user_id: uuid.UUID
    renter_name: str
    renter_email: str | None = None
    starts_at: datetime
    ends_at: datetime
    status: str
    refund_percent: int
    options: list[str]


class PriorityReservationResponse(BaseModel):
    block_id: uuid.UUID
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    reason: str
    title: str | None = None
    affected_bookings: list[AffectedBookingRead]
    undo_token: str
    undo_expires_at: datetime


class PriorityUndoRequest(BaseModel):
    undo_token: str = Field(min_length=8, max_length=256)


class BookingOverrideRequest(BaseModel):
    action: Literal["force_approve", "force_confirm", "force_reject", "force_cancel", "move_schedule"]
    reason: str = Field(min_length=10, max_length=2000)
    starts_at: datetime | None = None
    ends_at: datetime | None = None
    expected_version: int | None = Field(default=None, ge=1)
