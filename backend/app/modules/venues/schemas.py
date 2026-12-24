"""Pydantic schemas for venues, operating hours, availability, reviews, favourites, and publishing."""

import re
import uuid
from datetime import date, datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import BookingMode, ReviewStatus, VenueStatus
from app.core.publishing import FieldDiff
from app.modules.catalog.schemas import VenueAddonRead, VenueFacilityRead
from app.modules.media.schemas import VenueMediaRead
from app.modules.pricing.schemas import RateCardRead

VenueCategory = Literal[
    "auditorium",
    "seminar_hall",
    "gallery",
    "sports",
    "conference",
    "outdoor",
]

_TIME_RE = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")


class OperatingRange(BaseModel):
    open: str = Field(pattern=r"^\d{2}:\d{2}$")
    close: str = Field(pattern=r"^\d{2}:\d{2}$")

    @model_validator(mode="after")
    def validate_times(self) -> "OperatingRange":
        if not _TIME_RE.match(self.open) or not _TIME_RE.match(self.close):
            raise ValueError("Time must be HH:MM in 00:00..23:59.")
        if self.close <= self.open:
            raise ValueError("close time must be after open time.")
        return self


class VenueOperatingDay(BaseModel):
    closed: bool = False
    open: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    close: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    ranges: list[OperatingRange] = Field(default_factory=list)

    @model_validator(mode="after")
    def normalize_ranges(self) -> "VenueOperatingDay":
        if self.closed:
            return self
        if not self.ranges and self.open and self.close:
            self.ranges = [OperatingRange(open=self.open, close=self.close)]
        elif self.ranges and (self.open is None or self.close is None):
            self.open = self.ranges[0].open
            self.close = self.ranges[-1].close
        return self


def default_venue_hours() -> dict[str, dict[str, Any]]:
    base = {
        "closed": False,
        "open": "08:00",
        "close": "20:00",
        "ranges": [{"open": "08:00", "close": "20:00"}],
    }
    return {
        "mon": dict(base),
        "tue": dict(base),
        "wed": dict(base),
        "thu": dict(base),
        "fri": dict(base),
        "sat": dict(base),
        "sun": {"closed": True, "open": "08:00", "close": "20:00", "ranges": []},
    }


class VenueCreate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=120, pattern=r"^[a-z0-9-]+$")
    name: str = Field(min_length=2, max_length=200)
    category: VenueCategory = "seminar_hall"
    description: str = Field(min_length=1, max_length=20000)
    capacity: int = Field(ge=1, le=50000)
    location_text: str = Field(min_length=2, max_length=300)
    booking_mode: BookingMode = BookingMode.REQUEST
    approval_policy_id: uuid.UUID | None = None
    status: VenueStatus = VenueStatus.ACTIVE
    buffer_minutes: int = Field(default=30, ge=0, le=240)
    min_lead_hours: int = Field(default=24, ge=0, le=720)
    max_advance_days: int = Field(default=30, ge=1, le=365)
    max_duration_hours: int | None = Field(default=None, ge=1, le=720)
    hours: dict[str, VenueOperatingDay] | None = None
    tags: list[str] = Field(default_factory=list)
    rules_text: str | None = Field(default=None, max_length=20000)
    cleaning_fee_paise: int = Field(default=0, ge=0)
    sort_order: int | None = Field(default=None, ge=0)
    seating_layouts: dict[str, int] = Field(default_factory=dict)
    video_url: str | None = Field(default=None, max_length=1000)
    tour_360_url: str | None = Field(default=None, max_length=1000)
    cancellation_override: dict[str, Any] | None = None
    deposit_override: dict[str, Any] | None = None
    department_code: str | None = Field(default=None, max_length=40)
    hod_name: str | None = Field(default=None, max_length=120)
    hod_phone: str | None = Field(default=None, max_length=32)
    hod_email: str | None = Field(default=None, max_length=200)
    facility_ids: list[uuid.UUID] = Field(default_factory=list)
    addon_ids: list[uuid.UUID] = Field(default_factory=list)
    hourly_paise: int | None = Field(default=None, ge=0)
    half_day_paise: int | None = Field(default=None, ge=0)
    full_day_paise: int | None = Field(default=None, ge=0)
    half_day_hours: int = Field(default=5, ge=1, le=24)
    full_day_hours: int = Field(default=10, ge=1, le=24)
    publish_immediately: bool = True

    @model_validator(mode="after")
    def validate_rate_hours(self) -> "VenueCreate":
        if self.full_day_hours < self.half_day_hours:
            raise ValueError("full_day_hours must be >= half_day_hours.")
        return self


class VenueUpdate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=120, pattern=r"^[a-z0-9-]+$")
    name: str | None = Field(default=None, min_length=2, max_length=200)
    category: VenueCategory | None = None
    description: str | None = Field(default=None, min_length=1, max_length=20000)
    capacity: int | None = Field(default=None, ge=1, le=50000)
    location_text: str | None = Field(default=None, min_length=2, max_length=300)
    status: VenueStatus | None = None
    buffer_minutes: int | None = Field(default=None, ge=0, le=240)
    min_lead_hours: int | None = Field(default=None, ge=0, le=720)
    max_advance_days: int | None = Field(default=None, ge=1, le=365)
    max_duration_hours: int | None = Field(default=None, ge=1, le=720)
    hours: dict[str, VenueOperatingDay] | None = None
    tags: list[str] | None = None
    rules_text: str | None = Field(default=None, max_length=20000)
    cleaning_fee_paise: int | None = Field(default=None, ge=0)
    sort_order: int | None = Field(default=None, ge=0)
    seating_layouts: dict[str, int] | None = None
    video_url: str | None = Field(default=None, max_length=1000)
    tour_360_url: str | None = Field(default=None, max_length=1000)
    cancellation_override: dict[str, Any] | None = None
    deposit_override: dict[str, Any] | None = None
    department_code: str | None = Field(default=None, max_length=40)
    hod_name: str | None = Field(default=None, max_length=120)
    hod_phone: str | None = Field(default=None, max_length=32)
    hod_email: str | None = Field(default=None, max_length=200)


class VenueBookingModePatch(BaseModel):
    mode: BookingMode
    approval_policy_id: uuid.UUID | None = None


class VenueBookingModeResponse(BaseModel):
    venue_id: uuid.UUID
    booking_mode: str
    approval_policy_id: uuid.UUID | None
    in_flight_bookings_unaffected: int


class VenueCoordinatorsRequest(BaseModel):
    user_ids: list[uuid.UUID]


class VenuePublishRequest(BaseModel):
    confirmation_token: str = Field(min_length=16, max_length=256)
    change_note: str | None = Field(default=None, max_length=500)


class AvailabilityHint(BaseModel):
    date: date
    status: Literal["available", "limited", "booked", "closed"]
    free_hours: float


class MiniAvailabilityDay(BaseModel):
    date: date
    status: Literal["available", "limited", "booked", "closed"]
    open_windows: list[str]
    booked_count: int


class TimeWindow(BaseModel):
    starts_at: datetime
    ends_at: datetime
    kind: Literal["operating", "booked", "blocked", "free"]
    label: str | None = None


class VenueAvailabilityResponse(BaseModel):
    venue_id: uuid.UUID
    from_at: datetime
    to_at: datetime
    buffer_minutes: int
    operating_windows: list[TimeWindow]
    busy_windows: list[TimeWindow]
    free_windows: list[TimeWindow]


class VenueSummaryRead(BaseModel):
    id: uuid.UUID
    slug: str
    name: str
    category: str | None
    capacity: int
    location_text: str
    booking_mode: str
    status: str
    tags: list[str]
    starting_price_paise: int | None = None
    half_day_price_paise: int | None = None
    full_day_price_paise: int | None = None
    pricing_mode: str = "hourly"
    rating_avg: float | None = None
    review_count: int = 0
    cover_media: VenueMediaRead | None = None
    facilities: list[VenueFacilityRead] = Field(default_factory=list)
    seating_layouts: dict[str, int] = Field(default_factory=dict)
    availability_hint: AvailabilityHint | None = None


class VenueDetailRead(BaseModel):
    id: uuid.UUID
    slug: str
    name: str
    category: str | None
    description: str
    capacity: int
    seating_layouts: dict[str, int] = Field(default_factory=dict)
    location_text: str
    booking_mode: str
    approval_policy_id: uuid.UUID | None
    status: str
    buffer_minutes: int
    min_lead_hours: int
    max_advance_days: int
    max_duration_hours: int | None
    hours: dict[str, Any]
    tags: list[str]
    rules_text: str | None
    cleaning_fee_paise: int
    sort_order: int
    video_url: str | None = None
    tour_360_url: str | None = None
    cover_media: VenueMediaRead | None = None
    floorplan_media: VenueMediaRead | None = None
    media: list[VenueMediaRead] = Field(default_factory=list)
    facilities: list[VenueFacilityRead] = Field(default_factory=list)
    addons: list[VenueAddonRead] = Field(default_factory=list)
    rate_cards: list[RateCardRead] = Field(default_factory=list)
    starting_price_paise: int | None = None
    rating_avg: float | None = None
    review_count: int = 0
    mini_availability: list[MiniAvailabilityDay] = Field(default_factory=list)
    cancellation_override: dict[str, Any] | None = None
    deposit_override: dict[str, Any] | None = None
    created_at: datetime
    updated_at: datetime


class AdminVenueRead(VenueDetailRead):
    assigned_coordinator_ids: list[uuid.UUID] = Field(default_factory=list)
    department_code: str | None = None
    hod_name: str | None = None
    hod_phone: str | None = None
    hod_email: str | None = None
    published_version: int = 1
    has_pending_draft: bool = False
    pending_draft_content: dict[str, Any] | None = None
    archived_at: datetime | None = None


class VenueDraftPreviewResponse(BaseModel):
    venue_id: uuid.UUID
    published_version: int
    has_pending_draft: bool
    preview: VenueDetailRead
    diff_summary: list[FieldDiff]
    confirmation_token: str


class ReviewCreate(BaseModel):
    rating: int = Field(ge=1, le=5)
    comment: str | None = Field(default=None, max_length=2000)


class ReviewModerateRequest(BaseModel):
    status: ReviewStatus


class ReviewRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    booking_id: uuid.UUID
    user_id: uuid.UUID
    reviewer_name: str
    venue_id: uuid.UUID
    rating: int
    comment: str | None
    status: str
    created_at: datetime


class VenueReviewsPage(BaseModel):
    items: list[ReviewRead]
    next_cursor: str | None = None
    rating_avg: float | None = None
    review_count: int = 0
