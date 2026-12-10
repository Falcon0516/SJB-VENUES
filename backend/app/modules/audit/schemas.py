"""Pydantic schemas for audit log queries."""

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class AuditFieldDiff(BaseModel):
    field: str
    change_type: str = "modified"
    before: Any = None
    after: Any = None


class AuditLogRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    actor_id: uuid.UUID | None
    actor_role: str | None
    action: str
    entity: str
    entity_id: str | None
    before: dict[str, Any] | None
    after: dict[str, Any] | None
    diff: list[AuditFieldDiff] = Field(default_factory=list)
    summary: str = ""
    ip: str | None
    request_id: str | None
    created_at: datetime
