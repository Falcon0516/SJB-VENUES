"""Pydantic schemas for presigned media uploads, venue media, and variant responses."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import MediaKind

MediaPurpose = Literal[
    "venue_photo",
    "venue_video",
    "venue_360",
    "venue_floorplan",
    "addon_photo",
    "banner",
    "logo",
    "signature",
    "profile_photo",
    "institution_banner",
]


class MediaPresignRequest(BaseModel):
    filename: str = Field(min_length=1, max_length=255)
    mime: str = Field(min_length=3, max_length=120)
    size_bytes: int = Field(gt=0)
    purpose: MediaPurpose = "venue_photo"
    entity_id: uuid.UUID | None = None


class MediaPresignResponse(BaseModel):
    upload_url: str
    storage_key: str
    bucket: str
    public_url: str | None = None
    headers: dict[str, str] = Field(default_factory=dict)
    expires_in: int = 900


class VenueMediaCompleteRequest(BaseModel):
    storage_key: str | None = Field(default=None, max_length=500)
    external_url: str | None = Field(default=None, max_length=1000)
    kind: MediaKind = MediaKind.PHOTO
    caption: str | None = Field(default=None, max_length=300)
    alt_text: str | None = Field(default=None, max_length=300)
    sort_order: int | None = Field(default=None, ge=0)
    is_cover: bool = False
    process_sync: bool = False

    @model_validator(mode="after")
    def validate_source(self) -> "VenueMediaCompleteRequest":
        if not self.storage_key and not self.external_url:
            raise ValueError("Either storage_key or external_url must be provided.")
        if self.kind == MediaKind.PHOTO and not self.storage_key:
            raise ValueError("storage_key is required for photo uploads.")
        return self


class GenericMediaCompleteRequest(BaseModel):
    storage_key: str = Field(min_length=1, max_length=500)
    purpose: MediaPurpose = "banner"
    alt_text: str | None = Field(default=None, max_length=300)


class GenericMediaCompleteResponse(BaseModel):
    storage_key: str
    purpose: str
    width: int
    height: int
    size_bytes: int
    mime: str
    blurhash: str
    dominant_color: str
    url_variants: dict[str, Any]


class VenueMediaRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    venue_id: uuid.UUID
    storage_key: str | None
    kind: str
    caption: str | None
    alt_text: str | None = None
    sort_order: int
    is_cover: bool
    status: str = "ready"
    blurhash: str | None = None
    dominant_color: str | None = None
    url_variants: dict[str, Any] = Field(default_factory=dict)
    mime: str | None = None
    size_bytes: int | None = None
    width: int | None = None
    height: int | None = None
    created_at: datetime
    updated_at: datetime


class VenueMediaUpdateRequest(BaseModel):
    caption: str | None = Field(default=None, max_length=300)
    alt_text: str | None = Field(default=None, max_length=300)
    is_cover: bool | None = None


class VenueMediaReorderRequest(BaseModel):
    media_ids: list[uuid.UUID] = Field(min_length=1, max_length=100)


class AdminMediaUploadResponse(BaseModel):
    id: uuid.UUID
    public_url: str
    url: str
    storage_key: str
    purpose: str
    mime: str | None = None
    size_bytes: int | None = None
    width: int | None = None
    height: int | None = None
    blurhash: str | None = None
    dominant_color: str | None = None
    url_variants: dict[str, Any] = Field(default_factory=dict)
    venue_media: VenueMediaRead | None = None
