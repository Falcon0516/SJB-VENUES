"""Pydantic v2 request and response schemas for Principal/Staff AI decision support."""

import uuid
from datetime import date as date_type
from typing import Any, Literal

from pydantic import BaseModel, Field

from app.modules.staff_ai.formatter import AiFormattedBlock


class StaffAiAskRequest(BaseModel):
    query: str = Field(
        min_length=1,
        max_length=2000,
        description="Natural-language operational or approval question from Principal/Staff.",
    )
    date: date_type | None = Field(
        default=None,
        description="Optional IST target date (YYYY-MM-DD) for availability/calendar inspection.",
    )
    month: str | None = Field(
        default=None,
        pattern=r"^\d{4}-(0[1-9]|1[0-2])$",
        description="Optional IST month (YYYY-MM) for availability inspection.",
    )
    venue_id: uuid.UUID | None = None
    booking_id: uuid.UUID | None = None
    user_id: uuid.UUID | None = None
    history: list[dict[str, str]] = Field(
        default_factory=list,
        description="Optional prior chat turns [{role, content}].",
    )


class StaffAiAskResponse(BaseModel):
    query: str
    formatted_answer: str
    source: Literal["llm", "rules"]
    blocks: list[AiFormattedBlock] = Field(default_factory=list)
    actions: list[dict[str, str]] = Field(default_factory=list)
    verified_facts: dict[str, Any] = Field(default_factory=dict)


class StaffAiSummarizeRequest(BaseModel):
    scope: Literal["day", "month"]
    date: date_type | None = Field(
        default=None,
        description="Target IST date for scope='day' (defaults to today IST).",
    )
    month: str | None = Field(
        default=None,
        pattern=r"^\d{4}-(0[1-9]|1[0-2])$",
        description="Target IST month YYYY-MM for scope='month' (defaults to current IST month).",
    )
    venue_id: uuid.UUID | None = None


class StaffAiSummarizeResponse(BaseModel):
    scope: Literal["day", "month"]
    period_label: str
    formatted_answer: str
    source: Literal["llm", "rules"]
    blocks: list[AiFormattedBlock] = Field(default_factory=list)
    day_highlights: dict[str, Any] = Field(default_factory=dict)
    actions: list[dict[str, str]] = Field(default_factory=list)
