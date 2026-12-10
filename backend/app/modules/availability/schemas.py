"""Pydantic v2 schemas for availability, holds, staff calendar, and venue blocks."""

import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import BlockReason

DayAvailabilityStatus = Literal["free", "partial", "full", "closed", "blackout"]
SlotGranularity = Literal["hour", "day"]
CalendarColorKey = Literal[
    "confirmed",
    "pending_hold",
    "internal",
    "institute_priority",
    "maintenance",
]


class BookedRangeRead(BaseModel):
    starts_at: datetime
    ends_at: datetime
    blocked_starts_at: datetime
    blocked_ends_at: datetime
    kind: Literal["booking", "block", "hold"] = "booking"
    label: str = "Unavailable"


class HourlySlotRead(BaseModel):
    starts_at: datetime
    ends_at: datetime
    status: Literal["free", "unavailable", "closed", "blackout"]


class OperatingDayHoursRead(BaseModel):
    open: str
    close: str
    closed: bool


class DayAvailabilityRead(BaseModel):
    date: str
    status: DayAvailabilityStatus
    operating_hours: OperatingDayHoursRead
    booked_ranges: list[BookedRangeRead] = Field(default_factory=list)
    hourly_slots: list[HourlySlotRead] = Field(default_factory=list)


class VenueAvailabilityResponse(BaseModel):
    venue_id: uuid.UUID
    timezone: str = "Asia/Kolkata"
    granularity: SlotGranularity
    buffer_minutes: int
    min_lead_hours: int
    max_advance_days: int
    max_duration_hours: int
    earliest_bookable_at: datetime
    advance_window_ends_at: datetime
    operating_hours: dict[str, OperatingDayHoursRead]
    blackout_dates: list[str]
    days: list[DayAvailabilityRead]


class UnavailableVenueReason(BaseModel):
    venue_id: uuid.UUID
    code: str
    reason: str


class AvailabilitySearchResponse(BaseModel):
    starts_at: datetime
    ends_at: datetime
    available_venue_ids: list[uuid.UUID]
    unavailable: list[UnavailableVenueReason] = Field(default_factory=list)


class HoldCreateRequest(BaseModel):
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime

    @model_validator(mode="after")
    def validate_range(self) -> "HoldCreateRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class HoldRead(BaseModel):
    hold_id: str
    venue_id: uuid.UUID
    user_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    buffer_minutes: int
    expires_at: datetime


class SlotAlternativeRead(BaseModel):
    starts_at: datetime
    ends_at: datetime


class CalendarEventRead(BaseModel):
    id: uuid.UUID
    kind: Literal["booking", "block"]
    venue_id: uuid.UUID
    venue_name: str
    starts_at: datetime
    ends_at: datetime
    blocked_starts_at: datetime
    blocked_ends_at: datetime
    color_key: CalendarColorKey
    title: str
    reference: str | None = None
    status: str | None = None
    renter_name: str | None = None
    needs_principal: bool = False
    reason: str | None = None


class StaffCalendarResponse(BaseModel):
    from_at: datetime
    to_at: datetime
    events: list[CalendarEventRead]


class BlockCreateRequest(BaseModel):
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    reason: BlockReason
    title: str | None = Field(default=None, max_length=200)
    notes: str | None = Field(default=None, max_length=2000)
    recurring_weekly_count: int = Field(default=1, ge=1, le=52)
    allow_conflicts: bool = False

    @model_validator(mode="after")
    def validate_range(self) -> "BlockCreateRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class BlockConflictRead(BaseModel):
    booking_id: uuid.UUID
    reference: str
    starts_at: datetime
    ends_at: datetime
    status: str
    user_id: uuid.UUID
    renter_name: str | None = None
    options: list[str]


class BlockRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    reason: str
    title: str | None = None
    notes: str | None = None
    created_by: uuid.UUID | None = None
    is_active: bool
    created_at: datetime


class BlockCreateResponse(BaseModel):
    blocks: list[BlockRead]
    conflicts: list[BlockConflictRead] = Field(default_factory=list)
