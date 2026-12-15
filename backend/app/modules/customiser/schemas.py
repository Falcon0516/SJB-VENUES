"""Pydantic v2 request and response schemas for the venue customiser."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, Field


class CustomiserParseRequest(BaseModel):
    text: str = Field(
        min_length=1,
        max_length=2000,
        description="Free-text description of the event requirements.",
    )
    mode: Literal["describe", "guided"] = Field(
        default="describe",
        description="Input mode used by the client.",
    )


class ParsedChip(BaseModel):
    key: str
    label: str
    value: Any
    confidence: float = Field(ge=0.0, le=1.0)


class MissingFieldPrompt(BaseModel):
    key: str
    prompt: str


class CustomiserParseResponse(BaseModel):
    fields: dict[str, Any] = Field(default_factory=dict)
    chips: list[ParsedChip] = Field(default_factory=list)
    missing: list[MissingFieldPrompt] = Field(default_factory=list)
    source: Literal["llm", "rules"]


class CustomiserRecommendRequest(BaseModel):
    answers: dict[str, Any] = Field(
        default_factory=dict,
        description="Confirmed customiser answers (from guided form or edited parsed chips).",
    )
    mode: Literal["describe", "guided"] = Field(
        default="guided",
        description="Whether the recommendation came from guided mode or describe mode.",
    )
    raw_text: str | None = Field(
        default=None,
        max_length=2000,
        description="Optional original free text (redacted before persistence).",
    )
    include_alternatives: bool = Field(
        default=True,
        description="Whether to propose nearest available slots when requested window is full.",
    )


class VenueCoverInfo(BaseModel):
    url: str | None = None
    blurhash: str | None = None
    variants: dict[str, str] = Field(default_factory=dict)


class VenueSummary(BaseModel):
    id: uuid.UUID
    slug: str
    name: str
    category: str | None = None
    location_text: str
    cover: VenueCoverInfo | None = None
    capacity: int
    booking_mode: str


class PriceBreakdownLine(BaseModel):
    key: str
    label: str
    amount_paise: int
    sac: str | None = None
    rate_percent: int | None = None


class SuggestedAddon(BaseModel):
    addon_id: uuid.UUID
    slug: str
    name: str
    unit: str
    qty: int = Field(ge=1)
    unit_price_paise: int
    total_paise: int


class DateRangePrefill(BaseModel):
    starts_at: datetime
    ends_at: datetime


class BookingPrefillAddon(BaseModel):
    addon_id: uuid.UUID
    qty: int = Field(ge=1)


class BookingPrefill(BaseModel):
    venue_id: uuid.UUID
    attendees: int
    range: DateRangePrefill | None = None
    addons: list[BookingPrefillAddon] = Field(default_factory=list)
    layout: str
    event_type: str | None = None


class VenueRecommendation(BaseModel):
    venue: VenueSummary
    match_percent: int = Field(ge=0, le=100)
    label: str
    reasons: list[str] = Field(default_factory=list)
    reasons_facts: dict[str, Any] = Field(default_factory=dict)
    estimated_cost_paise: int
    subtotal_paise: int
    tax_paise: int
    deposit_paise: int
    breakdown: list[PriceBreakdownLine] = Field(default_factory=list)
    suggested_layout: str
    suggested_addons: list[SuggestedAddon] = Field(default_factory=list)
    missing_preferences: list[MissingFieldPrompt] = Field(default_factory=list)
    flags: list[str] = Field(default_factory=list)
    is_tight: bool = False
    is_over_budget: bool = False
    is_alternative_slot: bool = False
    score_components: dict[str, float] = Field(default_factory=dict)
    prefill: BookingPrefill


class CustomiserRecommendResponse(BaseModel):
    results: list[VenueRecommendation] = Field(default_factory=list)
    alternatives_note: str | None = None
    applied_weights: dict[str, float] = Field(default_factory=dict)


class CustomiserHistoryDeleteResponse(BaseModel):
    deleted_count: int
    message: str


class CustomiserAskRequest(BaseModel):
    query: str = Field(
        min_length=1,
        max_length=2000,
        description="Natural-language question or venue requirement for the AI concierge.",
    )
    history: list[dict[str, str]] = Field(
        default_factory=list,
        description="Prior chat turns as [{role, content}] for multi-turn clarification.",
    )
    confirmed_intent: str | None = Field(
        default=None,
        max_length=120,
        description="Optional selected clarification intent (e.g. 'sports_indoor_stadium', 'seminar_hall').",
    )


class VenueRedirectTarget(BaseModel):
    venue_detail_path: str
    venue_detail_label: str
    book_path: str
    book_label: str
    prefill: BookingPrefill


class CustomiserAskMatch(BaseModel):
    venue: VenueSummary
    match_percent: int = Field(ge=0, le=100)
    label: str
    reasons: list[str] = Field(default_factory=list)
    estimated_cost_paise: int
    rules_note: str | None = None
    redirect: VenueRedirectTarget


class CustomiserAskResponse(BaseModel):
    query: str
    formatted_answer: str
    source: Literal["llm", "rules"]
    matches: list[CustomiserAskMatch] = Field(default_factory=list)
    example_prompts: list[str] = Field(default_factory=list)
    needs_clarification: bool = False
    clarifying_questions: list[dict[str, Any]] = Field(default_factory=list)
    blocks: list[dict[str, Any]] = Field(default_factory=list)
