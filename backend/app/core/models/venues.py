"""Venues, catalog, pricing, approval policies, and escalation rule SQLAlchemy models."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import (
    BigInteger,
    Boolean,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base, SoftDeleteMixin, TimestampMixin, UUIDPrimaryKeyMixin, utc_now_dt
from app.core.enums import (
    AddonUnit,
    ApprovalPolicyMode,
    BookingMode,
    EscalationMatchMode,
    PricingRuleScope,
    VenueStatus,
)


class ApprovalPolicy(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "approval_policies"

    name: Mapped[str] = mapped_column(String(150), unique=True, nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    mode: Mapped[str] = mapped_column(
        String(32), default=ApprovalPolicyMode.ANY_ONE.value, nullable=False
    )
    steps: Mapped[list[dict[str, Any]]] = mapped_column(JSONB, nullable=False)
    reject_by_any: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    sla_hours: Mapped[int] = mapped_column(Integer, default=48, nullable=False)
    auto_expire_hours: Mapped[int] = mapped_column(Integer, default=120, nullable=False)
    payment_deadline_hours: Mapped[int] = mapped_column(Integer, default=24, nullable=False)
    is_default: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)


class EscalationRule(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "escalation_rules"

    name: Mapped[str] = mapped_column(String(200), nullable=False)
    match: Mapped[str] = mapped_column(
        String(16), default=EscalationMatchMode.ALL.value, nullable=False
    )
    conditions: Mapped[list[dict[str, Any]]] = mapped_column(JSONB, nullable=False)
    effect: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    priority: Mapped[int] = mapped_column(Integer, default=100, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    version: Mapped[int] = mapped_column(Integer, default=1, nullable=False)


class Venue(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "venues"

    slug: Mapped[str] = mapped_column(String(120), unique=True, nullable=False, index=True)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    category: Mapped[str | None] = mapped_column(String(80), nullable=True)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    capacity: Mapped[int] = mapped_column(Integer, nullable=False)
    location_text: Mapped[str] = mapped_column(String(300), nullable=False)
    booking_mode: Mapped[str] = mapped_column(
        String(32), default=BookingMode.REQUEST.value, nullable=False
    )
    approval_policy_id: Mapped[uuid.UUID | None] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("approval_policies.id", ondelete="SET NULL"),
        nullable=True,
    )
    status: Mapped[str] = mapped_column(
        String(32), default=VenueStatus.ACTIVE.value, nullable=False
    )
    buffer_minutes: Mapped[int] = mapped_column(Integer, default=30, nullable=False)
    min_lead_hours: Mapped[int] = mapped_column(Integer, default=24, nullable=False)
    max_advance_days: Mapped[int] = mapped_column(Integer, default=30, nullable=False)
    max_duration_hours: Mapped[int | None] = mapped_column(Integer, nullable=True)
    hours: Mapped[dict[str, Any]] = mapped_column(
        JSONB, default=dict, server_default="{}", nullable=False
    )
    tags: Mapped[list[str]] = mapped_column(
        ARRAY(Text), default=list, server_default="{}", nullable=False
    )
    rules_text: Mapped[str | None] = mapped_column(Text, nullable=True)
    cancellation_override: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    deposit_override: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    cleaning_fee_paise: Mapped[int] = mapped_column(BigInteger, default=0, nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    department_code: Mapped[str | None] = mapped_column(String(40), nullable=True)
    hod_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    hod_phone: Mapped[str | None] = mapped_column(String(32), nullable=True)
    hod_email: Mapped[str | None] = mapped_column(String(200), nullable=True)

    __table_args__ = (Index("ix_venues_status_sort", "status", "sort_order"),)


class VenueMedia(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "venue_media"

    venue_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("venues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    storage_key: Mapped[str | None] = mapped_column(Text, nullable=True)
    url_variants: Mapped[dict[str, Any]] = mapped_column(
        JSONB, default=dict, server_default="{}", nullable=False
    )
    blurhash: Mapped[str | None] = mapped_column(String(128), nullable=True)
    caption: Mapped[str | None] = mapped_column(String(300), nullable=True)
    sort_order: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    is_cover: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    kind: Mapped[str] = mapped_column(String(32), default="photo", nullable=False)
    mime: Mapped[str | None] = mapped_column(String(120), nullable=True)
    size_bytes: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    width: Mapped[int | None] = mapped_column(Integer, nullable=True)
    height: Mapped[int | None] = mapped_column(Integer, nullable=True)


class Facility(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "facilities"

    slug: Mapped[str] = mapped_column(String(100), unique=True, nullable=False)
    name: Mapped[str] = mapped_column(String(150), nullable=False)
    icon: Mapped[str] = mapped_column(String(100), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    sort_order: Mapped[int] = mapped_column(Integer, default=0, nullable=False)


class VenueFacility(Base):
    __tablename__ = "venue_facilities"

    venue_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("venues.id", ondelete="CASCADE"),
        primary_key=True,
    )
    facility_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("facilities.id", ondelete="CASCADE"),
        primary_key=True,
    )
    notes: Mapped[str | None] = mapped_column(String(255), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now_dt, server_default=text("now()"), nullable=False
    )


class Addon(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "addons"

    slug: Mapped[str] = mapped_column(String(100), unique=True, nullable=False)
    name: Mapped[str] = mapped_column(String(150), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    icon: Mapped[str | None] = mapped_column(String(100), nullable=True)
    photo_url: Mapped[str | None] = mapped_column(Text, nullable=True)
    unit: Mapped[str] = mapped_column(String(32), default=AddonUnit.PIECE.value, nullable=False)
    price_paise: Mapped[int] = mapped_column(BigInteger, nullable=False)
    min_qty: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    max_qty: Mapped[int] = mapped_column(Integer, default=100, nullable=False)
    stock: Mapped[int | None] = mapped_column(Integer, nullable=True)
    default_tags: Mapped[list[str]] = mapped_column(
        ARRAY(Text), default=list, server_default="{}", nullable=False
    )
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)


class VenueAddon(Base):
    __tablename__ = "venue_addons"

    venue_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("venues.id", ondelete="CASCADE"),
        primary_key=True,
    )
    addon_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("addons.id", ondelete="CASCADE"),
        primary_key=True,
    )
    price_override_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    max_qty_override: Mapped[int | None] = mapped_column(Integer, nullable=True)
    is_included: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utc_now_dt, server_default=text("now()"), nullable=False
    )


class RateCard(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "rate_cards"

    venue_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("venues.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    renter_category: Mapped[str] = mapped_column(String(32), nullable=False)
    hourly_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    half_day_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    full_day_paise: Mapped[int | None] = mapped_column(BigInteger, nullable=True)
    half_day_hours: Mapped[int] = mapped_column(Integer, default=4, nullable=False)
    full_day_hours: Mapped[int] = mapped_column(Integer, default=8, nullable=False)
    weekend_rule: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    peak_rule: Mapped[dict[str, Any] | None] = mapped_column(JSONB, nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    __table_args__ = (
        UniqueConstraint("venue_id", "renter_category", name="uq_rate_cards_venue_category"),
    )


class PricingRule(UUIDPrimaryKeyMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "pricing_rules"

    name: Mapped[str] = mapped_column(String(150), nullable=False)
    scope: Mapped[str] = mapped_column(
        String(32), default=PricingRuleScope.GLOBAL.value, nullable=False
    )
    venue_id: Mapped[uuid.UUID | None] = mapped_column(
        PG_UUID(as_uuid=True),
        ForeignKey("venues.id", ondelete="CASCADE"),
        nullable=True,
    )
    renter_category: Mapped[str | None] = mapped_column(String(32), nullable=True)
    type: Mapped[str] = mapped_column(String(32), nullable=False)
    config: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    priority: Mapped[int] = mapped_column(Integer, default=100, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
