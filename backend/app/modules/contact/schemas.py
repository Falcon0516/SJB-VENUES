"""Pydantic schemas for contact info, meeting slots, callback requests, and holiday blackouts."""

import re
import uuid
from datetime import date, datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import CallbackStatus

_TIME_RE = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")


class MeetingSlotCreate(BaseModel):
    day_of_week: int = Field(ge=0, le=6, description="0=Monday .. 6=Sunday")
    start_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    end_time: str = Field(pattern=r"^\d{2}:\d{2}$")
    slot_minutes: int = Field(default=30, ge=10, le=180)
    is_active: bool = True

    @model_validator(mode="after")
    def validate_times(self) -> "MeetingSlotCreate":
        if not _TIME_RE.match(self.start_time) or not _TIME_RE.match(self.end_time):
            raise ValueError("Time must be HH:MM in 00:00..23:59.")
        if self.end_time <= self.start_time:
            raise ValueError("end_time must be after start_time.")
        return self


class MeetingSlotUpdate(BaseModel):
    day_of_week: int | None = Field(default=None, ge=0, le=6)
    start_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    end_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    slot_minutes: int | None = Field(default=None, ge=10, le=180)
    is_active: bool | None = None


class MeetingSlotRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    day_of_week: int
    start_time: str
    end_time: str
    slot_minutes: int
    is_active: bool
    created_at: datetime
    updated_at: datetime


class PublicContactResponse(BaseModel):
    phones: list[str]
    email: str
    callback_hours: str
    meeting_slots_labels: list[str]
    meeting_link_template: str
    auto_reply: str
    recurring_meeting_slots: list[MeetingSlotRead]


class CallbackRequestCreate(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    phone: str = Field(min_length=7, max_length=32)
    email: str | None = Field(default=None, max_length=320)
    booking_id: uuid.UUID | None = None
    preferred_slot: str | None = Field(default=None, max_length=120)
    notes: str | None = Field(default=None, max_length=2000)


class CallbackRequestUpdate(BaseModel):
    status: CallbackStatus | None = None
    assigned_to: uuid.UUID | None = None
    meeting_link: str | None = Field(default=None, max_length=1000)
    notes: str | None = Field(default=None, max_length=2000)


class CallbackRequestRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    user_id: uuid.UUID | None
    booking_id: uuid.UUID | None
    name: str
    phone: str
    email: str | None
    preferred_slot: str | None
    notes: str | None
    status: str
    assigned_to: uuid.UUID | None
    meeting_link: str | None
    resolved_at: datetime | None
    created_at: datetime
    updated_at: datetime
    auto_reply: str | None = None


class BlackoutCreateRequest(BaseModel):
    date: date
    title: str = Field(min_length=2, max_length=200)
    notes: str | None = Field(default=None, max_length=1000)
    venue_ids: list[uuid.UUID] | None = Field(
        default=None,
        description="Leave null or empty to apply holiday blackout across all active venues.",
    )


class BlackoutRead(BaseModel):
    id: uuid.UUID
    venue_id: uuid.UUID
    starts_at: datetime
    ends_at: datetime
    reason: str
    title: str | None
    notes: str | None
    is_active: bool
    created_at: datetime
    meta: dict[str, Any] = Field(default_factory=dict)
