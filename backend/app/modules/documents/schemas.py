"""Pydantic schemas for renter private document vault and staff document verification."""

import uuid
from datetime import datetime

from pydantic import AliasChoices, BaseModel, Field

from app.core.enums import DocumentKind


class DocumentPresignRequest(BaseModel):
    filename: str = Field(min_length=1, max_length=255)
    mime: str = Field(min_length=3, max_length=160)
    size_bytes: int = Field(gt=0)
    kind: DocumentKind = DocumentKind.OTHER


class DocumentRegisterRequest(BaseModel):
    storage_key: str = Field(min_length=1, max_length=500)
    kind: DocumentKind = DocumentKind.OTHER
    filename: str | None = Field(
        default=None,
        min_length=1,
        max_length=255,
        validation_alias=AliasChoices("filename", "file_name"),
    )
    mime: str | None = Field(default=None, max_length=160)
    size_bytes: int | None = Field(
        default=None,
        gt=0,
        validation_alias=AliasChoices("size_bytes", "size"),
    )
    booking_id: uuid.UUID | None = None


class DocumentRead(BaseModel):
    id: uuid.UUID
    user_id: uuid.UUID | None = None
    booking_id: uuid.UUID | None = None
    kind: str
    file_name: str
    filename: str
    mime: str
    size_bytes: int
    size: int
    status: str
    verified: bool
    rejection_reason: str | None = None
    preview_url: str
    created_at: datetime
    updated_at: datetime


class StaffDocumentVerifyRequest(BaseModel):
    verified: bool
    note: str | None = Field(default=None, max_length=1000)


class DocumentDeleteResponse(BaseModel):
    status: str = "DELETED"
    id: uuid.UUID
