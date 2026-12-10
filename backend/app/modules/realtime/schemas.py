"""Pydantic v2 schemas for staff SSE stream tokens and realtime events."""

from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field


class StreamTokenResponse(BaseModel):
    token: str
    expires_in: int = Field(description="Token TTL in seconds")
    expires_at: datetime
    stream_url: str


class RealtimeEventEnvelope(BaseModel):
    id: int
    event: str
    scope: str
    payload: dict[str, Any] = Field(default_factory=dict)
    actor_id: str | None = None
    occurred_at: datetime
