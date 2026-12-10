"""Pydantic schemas for facilities, add-ons, venue catalogue links, and reordering."""

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import AddonUnit
from app.core.publishing import FieldDiff


class FacilityCreate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=100, pattern=r"^[a-z0-9-]+$")
    name: str = Field(min_length=2, max_length=150)
    icon: str = Field(min_length=1, max_length=8000)
    description: str | None = Field(default=None, max_length=1000)
    sort_order: int = Field(default=0, ge=0)


class FacilityUpdate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=100, pattern=r"^[a-z0-9-]+$")
    name: str | None = Field(default=None, min_length=2, max_length=150)
    icon: str | None = Field(default=None, min_length=1, max_length=8000)
    description: str | None = Field(default=None, max_length=1000)
    sort_order: int | None = Field(default=None, ge=0)


class FacilityRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    slug: str
    name: str
    icon: str
    description: str | None
    sort_order: int
    archived_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class VenueFacilityRead(BaseModel):
    id: uuid.UUID
    slug: str
    name: str
    icon: str
    description: str | None
    notes: str | None = None
    sort_order: int = 0


class ReorderRequest(BaseModel):
    ids: list[uuid.UUID] = Field(min_length=1, max_length=200)


class FacilityAssignRequest(BaseModel):
    venue_ids: list[uuid.UUID] = Field(min_length=1, max_length=100)
    notes: str | None = Field(default=None, max_length=255)


class VenueFacilityItem(BaseModel):
    facility_id: uuid.UUID
    notes: str | None = Field(default=None, max_length=255)


class VenueFacilitiesReplaceRequest(BaseModel):
    items: list[VenueFacilityItem]


class AddonCreate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=100, pattern=r"^[a-z0-9-]+$")
    name: str = Field(min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=2000)
    icon: str | None = Field(default=None, max_length=100)
    photo_url: str | None = Field(default=None, max_length=1000)
    unit: AddonUnit = AddonUnit.PIECE
    price_paise: int = Field(ge=0)
    min_qty: int = Field(default=1, ge=1, le=10000)
    max_qty: int = Field(default=100, ge=1, le=10000)
    stock: int | None = Field(default=None, ge=0, le=100000)
    default_tags: list[str] = Field(default_factory=list)
    is_active: bool = True

    @model_validator(mode="after")
    def validate_qty_bounds(self) -> "AddonCreate":
        if self.max_qty < self.min_qty:
            raise ValueError("max_qty must be >= min_qty.")
        return self


class AddonUpdate(BaseModel):
    slug: str | None = Field(default=None, min_length=2, max_length=100, pattern=r"^[a-z0-9-]+$")
    name: str | None = Field(default=None, min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=2000)
    icon: str | None = Field(default=None, max_length=100)
    photo_url: str | None = Field(default=None, max_length=1000)
    unit: AddonUnit | None = None
    price_paise: int | None = Field(default=None, ge=0)
    min_qty: int | None = Field(default=None, ge=1, le=10000)
    max_qty: int | None = Field(default=None, ge=1, le=10000)
    stock: int | None = Field(default=None, ge=0, le=100000)
    default_tags: list[str] | None = None
    is_active: bool | None = None


class AddonRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    slug: str
    name: str
    description: str | None
    icon: str | None
    photo_url: str | None
    unit: str
    price_paise: int
    min_qty: int
    max_qty: int
    stock: int | None
    default_tags: list[str]
    is_active: bool
    archived_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class VenueAddonRead(BaseModel):
    id: uuid.UUID
    slug: str
    name: str
    description: str | None
    icon: str | None
    photo_url: str | None
    unit: str
    price_paise: int
    base_price_paise: int
    price_override_paise: int | None
    min_qty: int
    max_qty: int
    stock: int | None
    available_stock: int | None = None
    is_included: bool
    default_tags: list[str]


class AddonVenueAssignmentItem(BaseModel):
    venue_id: uuid.UUID
    price_override_paise: int | None = Field(default=None, ge=0)
    max_qty_override: int | None = Field(default=None, ge=1, le=10000)
    is_included: bool = False


class AddonAssignRequest(BaseModel):
    assignments: list[AddonVenueAssignmentItem] = Field(min_length=1, max_length=100)


class VenueAddonItem(BaseModel):
    addon_id: uuid.UUID
    price_override_paise: int | None = Field(default=None, ge=0)
    max_qty_override: int | None = Field(default=None, ge=1, le=10000)
    is_included: bool = False


class VenueAddonsReplaceRequest(BaseModel):
    items: list[VenueAddonItem]


class AddonDraftResponse(BaseModel):
    addon_id: uuid.UUID
    published_version: int
    has_pending_draft: bool
    draft: dict[str, Any]
    diff_summary: list[FieldDiff]
    confirmation_token: str


class PublishConfirmRequest(BaseModel):
    confirmation_token: str = Field(min_length=16, max_length=256)
    change_note: str | None = Field(default=None, max_length=500)
