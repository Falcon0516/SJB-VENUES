"""Pydantic schemas for CMS content blocks, draft/preview/publish, and branding."""

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, Field

from app.core.publishing import FieldDiff


class CmsBlockDraftUpdate(BaseModel):
    content: dict[str, Any]
    locale: str = Field(default="en", min_length=2, max_length=16)


class CmsBlockPublicRead(BaseModel):
    key: str
    locale: str
    version: int
    status: str
    content: dict[str, Any]
    published_at: datetime | None = None
    live_cancellation_policy: dict[str, Any] | None = None


class CmsBlockAdminSummary(BaseModel):
    key: str
    locale: str
    published_version: int
    has_pending_draft: bool
    published_at: datetime | None = None
    updated_at: datetime | None = None
    content: dict[str, Any] = Field(default_factory=dict)
    draft_content: dict[str, Any] | None = None
    title: str | None = None
    body_html: str | None = None


class CmsBlockPreviewResponse(BaseModel):
    key: str
    locale: str
    published_version: int
    has_pending_draft: bool
    preview: CmsBlockPublicRead
    diff_summary: list[FieldDiff]
    confirmation_token: str


class CmsPublishRequest(BaseModel):
    confirmation_token: str = Field(min_length=16, max_length=256)
    change_note: str | None = Field(default=None, max_length=500)
    locale: str = Field(default="en", min_length=2, max_length=16)


class CmsVersionItem(BaseModel):
    version: int
    locale: str
    status: str
    change_note: str | None = None
    created_by: uuid.UUID | None = None
    created_at: datetime
    content: dict[str, Any]
