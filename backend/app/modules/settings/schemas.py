"""Strict Pydantic v2 schemas for every canonical settings key."""

import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

from app.core.enums import (
    DepositMode,
    TaxPriceEntryMode,
    TaxRoundingMode,
)


class OperatingHoursDay(BaseModel):
    open: str = Field(default="08:00", pattern=r"^\d{2}:\d{2}$")
    close: str = Field(default="20:00", pattern=r"^\d{2}:\d{2}$")
    closed: bool = False


class OperatingHoursConfig(BaseModel):
    mon: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    tue: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    wed: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    thu: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    fri: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    sat: OperatingHoursDay = Field(default_factory=OperatingHoursDay)
    sun: OperatingHoursDay = Field(
        default_factory=lambda: OperatingHoursDay(open="08:00", close="20:00", closed=True)
    )


class CancellationTier(BaseModel):
    min_hours_before: int = Field(ge=0)
    refund_percent: int = Field(ge=0, le=100)


class ReschedulePolicy(BaseModel):
    allowed: bool = True
    min_hours_before: int = Field(default=48, ge=0)
    max_times: int = Field(default=1, ge=0, le=10)
    fee_paise: int = Field(default=0, ge=0)


def _default_applies_to() -> list[Literal["rental", "addons", "cleaning"]]:
    return ["rental", "addons", "cleaning"]


class CancellationConfig(BaseModel):
    tiers: list[CancellationTier] = Field(min_length=1)
    applies_to: list[Literal["rental", "addons", "cleaning"]] = Field(
        default_factory=_default_applies_to
    )
    non_refundable_fees_paise: int = Field(default=0, ge=0)
    staff_initiated_refund_percent: int = Field(default=100, ge=0, le=100)
    institute_priority_refund_percent: int = Field(default=100, ge=0, le=100)
    reschedule: ReschedulePolicy = Field(default_factory=ReschedulePolicy)


class DepositPolicyConfig(BaseModel):
    enabled: bool = True
    mode: DepositMode = DepositMode.FIXED
    fixed_paise: int = Field(default=500_000, ge=0)
    percent: int = Field(default=10, ge=0, le=100)
    min_paise: int = Field(default=200_000, ge=0)
    max_paise: int = Field(default=2_500_000, ge=0)
    by_renter_type: dict[str, float] = Field(
        default_factory=lambda: {
            "external_organisation": 1.0,
            "external_individual": 1.0,
        }
    )
    release_after_hours: int = Field(default=72, ge=0, le=720)
    allow_deductions: bool = True

    @model_validator(mode="after")
    def validate_min_max(self) -> "DepositPolicyConfig":
        if self.max_paise < self.min_paise:
            raise ValueError("max_paise must be >= min_paise")
        return self


class TaxLineConfig(BaseModel):
    key: str = Field(min_length=1, max_length=64)
    label: str = Field(min_length=1, max_length=120)
    sac: str = Field(min_length=4, max_length=12)
    rate_percent: int = Field(ge=0, le=100)


class TaxConfig(BaseModel):
    gst_enabled: bool = True
    gstin: str = Field(default="", max_length=15)
    legal_name: str = Field(default="SJB Institute of Technology", min_length=1, max_length=200)
    state_code: str = Field(default="29", min_length=1, max_length=10)
    state_name: str = Field(default="Karnataka", min_length=1, max_length=100)
    price_entry_mode: TaxPriceEntryMode = TaxPriceEntryMode.EXCLUSIVE
    lines: list[TaxLineConfig] = Field(min_length=1)
    deposit_taxable: bool = False
    split_cgst_sgst_when_same_state: bool = True
    rounding: TaxRoundingMode = TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL
    notes: str = "Placeholder GST/SAC values — to be confirmed with the college accounts office."


class InvoiceNumberingConfig(BaseModel):
    pattern: str = Field(default="SJB/{FY}/{SEQ:5}", min_length=3, max_length=64)
    fy_start_month: int = Field(default=4, ge=1, le=12)


class ContactAdminConfig(BaseModel):
    phones: list[str] = Field(default_factory=lambda: ["+91-80-28612445"])
    email: str = "venues@sjbit.edu.in"
    callback_hours: str = "Mon–Sat, 09:00 AM to 05:00 PM IST"
    meeting_slots: list[str] = Field(
        default_factory=lambda: ["10:00 AM", "11:30 AM", "02:30 PM", "04:00 PM"]
    )
    meeting_link_template: str = "https://meet.sjbit.local/venue-desk-{code}"
    auto_reply: str = (
        "Thank you for contacting the SJB Institute of Technology Venue Desk. "
        "Our administration team will call you back within the configured office hours."
    )


ALLOWED_ACCENT_TOKENS = {
    "navy",
    "brass",
    "deep_navy",
    "#14233C",
    "#B88A44",
    "#0D1829",
    "#0F2238",
    "#B08D57",
    "#0A1827",
}


class BrandingConfig(BaseModel):
    logo_url: str | None = None
    accent_color: str = "brass"
    institution_name: str = "SJB Institute of Technology"
    short_name: str = "SJBIT"
    address: str = "No. 67, BGS Health & Education City, Uttarahalli Road, Kengeri, Bengaluru 560060"
    gst_header: str = "SJB Institute of Technology — Venue Services"
    invoice_footer: str = (
        "Thank you for hosting your event at SJB Institute of Technology, Kengeri, Bengaluru."
    )

    @model_validator(mode="after")
    def validate_accent(self) -> "BrandingConfig":
        if self.accent_color not in ALLOWED_ACCENT_TOKENS:
            raise ValueError(
                f"accent_color must be one of the curated palette tokens: {sorted(ALLOWED_ACCENT_TOKENS)}"
            )
        return self


class AIWeightsConfig(BaseModel):
    capacity: float = Field(default=0.30, ge=0.0, le=1.0)
    facilities: float = Field(default=0.25, ge=0.0, le=1.0)
    budget: float = Field(default=0.20, ge=0.0, le=1.0)
    availability: float = Field(default=0.15, ge=0.0, le=1.0)
    extras: float = Field(default=0.10, ge=0.0, le=1.0)

    @model_validator(mode="after")
    def validate_sum(self) -> "AIWeightsConfig":
        total = self.capacity + self.facilities + self.budget + self.availability + self.extras
        if abs(total - 1.0) > 1e-4:
            raise ValueError(f"AI weights must sum to 1.0 (got {total:.4f}).")
        return self


class ChannelToggle(BaseModel):
    email: bool = True
    push: bool = True
    in_app: bool = True
    sms: bool = False


class SettingRead(BaseModel):
    key: str
    value: Any
    version: int
    is_public: bool
    write_permission: str
    description: str
    updated_at: datetime | None = None


class SettingUpdateRequest(BaseModel):
    value: Any
    change_note: str | None = Field(default=None, max_length=500)


class SettingVersionRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    key: str
    version: int
    value: Any
    change_note: str | None
    updated_by: uuid.UUID | None
    created_at: datetime
