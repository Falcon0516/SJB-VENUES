"""Pydantic schemas for pricing calculations, rate cards, pricing rules, and cancellation preview."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import (
    PricingRuleScope,
    PricingRuleType,
    RenterCategory,
    TaxPriceEntryMode,
    TaxRoundingMode,
)


class SelectedAddonRequest(BaseModel):
    addon_id: uuid.UUID
    qty: int = Field(ge=1, le=10000)


class PriceQuoteRequest(BaseModel):
    venue_id: uuid.UUID
    renter_category: RenterCategory = RenterCategory.EXTERNAL_INDIVIDUAL
    starts_at: datetime
    ends_at: datetime
    addons: list[SelectedAddonRequest] = Field(default_factory=list)
    customer_state_code: str | None = Field(default=None, max_length=10)
    promo_code: str | None = Field(default=None, max_length=64)
    include_deposit: bool = True

    @model_validator(mode="after")
    def check_time_range(self) -> "PriceQuoteRequest":
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be strictly after starts_at.")
        return self


class PriceLine(BaseModel):
    key: str
    category: Literal["rental", "surcharge", "addons", "cleaning", "discount", "tax", "round_off", "deposit"]
    label: str
    quantity: str
    unit: str
    unit_price_paise: int
    amount_paise: int
    taxable: bool
    refundable: bool


class TaxBreakdownLine(BaseModel):
    key: str
    label: str
    sac: str
    rate_percent: int
    taxable_paise: int
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    total_tax_paise: int


class PriceQuote(BaseModel):
    venue_id: uuid.UUID
    venue_name: str
    renter_category: RenterCategory
    starts_at: datetime
    ends_at: datetime
    duration_minutes: int
    rate_strategy: str
    lines: list[PriceLine]
    explanations: list[str]
    rental_paise: int
    surcharges_paise: int
    addons_paise: int
    cleaning_paise: int
    discounts_paise: int
    subtotal_paise: int
    tax_paise: int
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    round_off_paise: int
    deposit_paise: int
    total_paise: int
    tax_breakdown: list[TaxBreakdownLine]
    place_of_supply_state_code: str
    gst_enabled: bool
    price_entry_mode: TaxPriceEntryMode
    rounding: TaxRoundingMode
    quote_hash: str
    generated_at: datetime

    def snapshot(self) -> dict[str, Any]:
        """Return canonical JSON-serialisable snapshot for booking storage."""
        return self.model_dump(mode="json")


class RateCardCreate(BaseModel):
    venue_id: uuid.UUID
    renter_category: RenterCategory
    hourly_paise: int | None = Field(default=None, ge=0)
    half_day_paise: int | None = Field(default=None, ge=0)
    full_day_paise: int | None = Field(default=None, ge=0)
    half_day_hours: int = Field(default=5, ge=1, le=24)
    full_day_hours: int = Field(default=10, ge=1, le=24)
    weekend_rule: dict[str, Any] | None = None
    peak_rule: dict[str, Any] | None = None
    is_active: bool = True

    @model_validator(mode="after")
    def validate_hours_and_rates(self) -> "RateCardCreate":
        if self.full_day_hours < self.half_day_hours:
            raise ValueError("full_day_hours must be >= half_day_hours.")
        if self.hourly_paise is None and self.half_day_paise is None and self.full_day_paise is None:
            raise ValueError("At least one of hourly_paise, half_day_paise, or full_day_paise must be set.")
        return self


class RateCardUpdate(BaseModel):
    hourly_paise: int | None = Field(default=None, ge=0)
    half_day_paise: int | None = Field(default=None, ge=0)
    full_day_paise: int | None = Field(default=None, ge=0)
    half_day_hours: int | None = Field(default=None, ge=1, le=24)
    full_day_hours: int | None = Field(default=None, ge=1, le=24)
    weekend_rule: dict[str, Any] | None = None
    peak_rule: dict[str, Any] | None = None
    is_active: bool | None = None


class RateCardBulkPatchItem(BaseModel):
    id: uuid.UUID
    hourly_paise: int | None = Field(default=None, ge=0)
    half_day_paise: int | None = Field(default=None, ge=0)
    full_day_paise: int | None = Field(default=None, ge=0)
    half_day_hours: int | None = Field(default=None, ge=1, le=24)
    full_day_hours: int | None = Field(default=None, ge=1, le=24)
    weekend_rule: dict[str, Any] | None = None
    peak_rule: dict[str, Any] | None = None
    is_active: bool | None = None


class RateCardBulkPatchRequest(BaseModel):
    items: list[RateCardBulkPatchItem] = Field(min_length=1, max_length=100)


class RateCardRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    venue_id: uuid.UUID
    renter_category: str
    hourly_paise: int | None
    half_day_paise: int | None
    full_day_paise: int | None
    half_day_hours: int
    full_day_hours: int
    weekend_rule: dict[str, Any] | None
    peak_rule: dict[str, Any] | None
    is_active: bool
    archived_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class PricingRuleCreate(BaseModel):
    name: str = Field(min_length=2, max_length=150)
    scope: PricingRuleScope = PricingRuleScope.GLOBAL
    venue_id: uuid.UUID | None = None
    renter_category: RenterCategory | None = None
    type: PricingRuleType
    config: dict[str, Any]
    priority: int = Field(default=100, ge=0, le=10000)
    is_active: bool = True

    @model_validator(mode="after")
    def validate_scope_target(self) -> "PricingRuleCreate":
        if self.scope == PricingRuleScope.VENUE and self.venue_id is None:
            raise ValueError("venue_id is required when scope is 'venue'.")
        if self.scope == PricingRuleScope.CATEGORY and self.renter_category is None:
            raise ValueError("renter_category is required when scope is 'category'.")
        percent = self.config.get("percent")
        if percent is not None and not (0 <= int(percent) <= 100):
            raise ValueError("config.percent must be between 0 and 100.")
        fixed = self.config.get("fixed_paise")
        if fixed is not None and int(fixed) < 0:
            raise ValueError("config.fixed_paise must be >= 0.")
        return self


class PricingRuleUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=150)
    scope: PricingRuleScope | None = None
    venue_id: uuid.UUID | None = None
    renter_category: RenterCategory | None = None
    type: PricingRuleType | None = None
    config: dict[str, Any] | None = None
    priority: int | None = Field(default=None, ge=0, le=10000)
    is_active: bool | None = None


class PricingRuleRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    scope: str
    venue_id: uuid.UUID | None
    renter_category: str | None
    type: str
    config: dict[str, Any]
    priority: int
    is_active: bool
    summary: str
    archived_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class CancellationPreviewRequest(BaseModel):
    booking_amount_paise: int = Field(ge=0)
    hours_before: int = Field(ge=0)
    venue_id: uuid.UUID | None = None
    initiated_by: Literal["renter", "staff", "institute_priority"] = "renter"
    rental_paise: int | None = Field(default=None, ge=0)
    addons_paise: int | None = Field(default=None, ge=0)
    cleaning_paise: int | None = Field(default=None, ge=0)


class CancellationPreviewResponse(BaseModel):
    booking_amount_paise: int
    eligible_amount_paise: int
    hours_before: int
    initiated_by: str
    refund_percent: int
    non_refundable_fees_paise: int
    refund_paise: int
    retained_paise: int
    explanation: str
