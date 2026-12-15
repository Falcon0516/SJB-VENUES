"""Pricing calculation, add-on stock locking, payment/refund bridge, and notification dispatch."""

import asyncio
import hashlib
import importlib
import json
import math
import re
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import NoneLLMAdapter
from app.adapters.registry import AdapterRegistry
from app.core.config import get_settings
from app.core.enums import (
    DepositMode,
    DepositStatus,
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
    PaymentStatus,
    PricingRuleType,
    RefundStatus,
    RenterCategory,
    TaxPriceEntryMode,
    TaxRoundingMode,
)
from app.core.errors import AppError
from app.core.logging import get_logger
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.models.payments import Deposit, Payment, Refund
from app.core.models.venues import Addon, PricingRule, RateCard, Venue, VenueAddon
from app.core.money import round_nearest_rupee_paise
from app.core.time import ensure_utc, to_ist, utc_now
from app.modules.settings import service as settings_service

logger = get_logger(__name__)

NOTIF_PENDING_PREFIX = "notif:pending:"
NOTIF_CANCELLED_PREFIX = "notif:cancelled:"
NOTIF_DELIVERED_PREFIX = "notif:delivered:"


@dataclass(frozen=True, slots=True)
class AddonSelection:
    addon_id: uuid.UUID
    qty: int


@dataclass(frozen=True, slots=True)
class PriceQuoteResult:
    rental_paise: int
    surcharge_paise: int
    addons_total_paise: int
    cleaning_paise: int
    discount_paise: int
    taxable_subtotal_paise: int
    tax_paise: int
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    deposit_paise: int
    total_paise: int
    quote_hash: str
    addon_lines: list[dict[str, Any]]
    snapshot: dict[str, Any]


def _percent_paise(amount_paise: int, percent: int | float) -> int:
    dec = (Decimal(amount_paise) * Decimal(str(percent))) / Decimal(100)
    return int(dec.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def _compute_rental_paise(rate_card: RateCard | None, duration_hours: float) -> tuple[int, str]:
    if rate_card is None:
        return 0, "none"

    hours_ceil = max(1, math.ceil(duration_hours))
    candidates: list[tuple[int, str]] = []

    if rate_card.hourly_paise is not None:
        candidates.append((hours_ceil * int(rate_card.hourly_paise), "hourly"))

    if rate_card.half_day_paise is not None:
        if hours_ceil <= rate_card.half_day_hours:
            candidates.append((int(rate_card.half_day_paise), "half_day"))
        elif rate_card.hourly_paise is not None:
            extra_h = hours_ceil - rate_card.half_day_hours
            candidates.append(
                (
                    int(rate_card.half_day_paise) + extra_h * int(rate_card.hourly_paise),
                    "half_day_plus_hourly",
                )
            )
        else:
            halves = math.ceil(hours_ceil / max(1, rate_card.half_day_hours))
            candidates.append((halves * int(rate_card.half_day_paise), "half_day"))

    if rate_card.full_day_paise is not None:
        full_days = hours_ceil // max(1, rate_card.full_day_hours)
        rem_hours = hours_ceil % max(1, rate_card.full_day_hours)
        if rem_hours == 0:
            candidates.append((max(1, full_days) * int(rate_card.full_day_paise), "full_day"))
        else:
            candidates.append(
                ((full_days + 1) * int(rate_card.full_day_paise), "full_day")
            )
            if full_days >= 1:
                if rate_card.half_day_paise is not None and rem_hours <= rate_card.half_day_hours:
                    candidates.append(
                        (
                            full_days * int(rate_card.full_day_paise)
                            + int(rate_card.half_day_paise),
                            "full_day_plus_half_day",
                        )
                    )
                if rate_card.hourly_paise is not None:
                    candidates.append(
                        (
                            full_days * int(rate_card.full_day_paise)
                            + rem_hours * int(rate_card.hourly_paise),
                            "full_day_plus_hourly",
                        )
                    )

    if not candidates:
        return 0, "none"
    return min(candidates, key=lambda item: item[0])


def _is_weekend_range(starts_at: datetime, ends_at: datetime) -> bool:
    start_ist = to_ist(starts_at).date()
    end_ist_dt = to_ist(ends_at)
    end_ist = end_ist_dt.date()
    if end_ist_dt.hour == 0 and end_ist_dt.minute == 0 and end_ist > start_ist:
        end_ist = end_ist - timedelta(days=1)
    cur = start_ist
    while cur <= end_ist:
        if cur.weekday() in (5, 6):
            return True
        cur += timedelta(days=1)
    return False


def compute_quote_hash(
    *,
    venue_id: uuid.UUID,
    starts_at: datetime,
    ends_at: datetime,
    renter_type: str,
    addon_lines: list[dict[str, Any]],
    taxable_subtotal_paise: int,
    tax_paise: int,
    deposit_paise: int,
    total_paise: int,
) -> str:
    payload = {
        "venue_id": str(venue_id),
        "starts_at": ensure_utc(starts_at).isoformat(),
        "ends_at": ensure_utc(ends_at).isoformat(),
        "renter_type": renter_type,
        "addons": sorted(
            [
                {
                    "addon_id": str(a["addon_id"]),
                    "qty": int(a["qty"]),
                    "total_paise": int(a["total_paise"]),
                }
                for a in addon_lines
            ],
            key=lambda x: str(x["addon_id"]),
        ),
        "taxable_subtotal_paise": taxable_subtotal_paise,
        "tax_paise": tax_paise,
        "deposit_paise": deposit_paise,
        "total_paise": total_paise,
    }
    raw = json.dumps(payload, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


async def _try_external_pricing_service(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    renter_type: str,
    user: User,
    starts_at: datetime,
    ends_at: datetime,
    addons_req: list[AddonSelection],
) -> PriceQuoteResult | None:
    """Delegate quote math to A02's `app.modules.pricing.service` if present and compatible."""
    try:
        mod = importlib.import_module("app.modules.pricing.service")
    except Exception:
        return None
    calc_fn = getattr(mod, "calculate_booking_quote", None)
    if calc_fn is None:
        return None
    try:
        res = await calc_fn(
            db,
            redis,
            venue=venue,
            renter_type=renter_type,
            user=user,
            starts_at=starts_at,
            ends_at=ends_at,
            addons=[{"addon_id": a.addon_id, "qty": a.qty} for a in addons_req],
        )
        if isinstance(res, PriceQuoteResult):
            return res
        if isinstance(res, dict) and "total_paise" in res and "quote_hash" in res:
            return PriceQuoteResult(
                rental_paise=int(res.get("rental_paise", 0)),
                surcharge_paise=int(res.get("surcharge_paise", 0)),
                addons_total_paise=int(res.get("addons_total_paise", 0)),
                cleaning_paise=int(res.get("cleaning_paise", 0)),
                discount_paise=int(res.get("discount_paise", 0)),
                taxable_subtotal_paise=int(res.get("taxable_subtotal_paise", 0)),
                tax_paise=int(res.get("tax_paise", 0)),
                cgst_paise=int(res.get("cgst_paise", 0)),
                sgst_paise=int(res.get("sgst_paise", 0)),
                igst_paise=int(res.get("igst_paise", 0)),
                deposit_paise=int(res.get("deposit_paise", 0)),
                total_paise=int(res["total_paise"]),
                quote_hash=str(res["quote_hash"]),
                addon_lines=list(res.get("addon_lines", [])),
                snapshot=dict(res.get("snapshot", res)),
            )
    except Exception:
        logger.debug("external_pricing_service_fallback")
    return None


async def calculate_quote_and_lock_addons(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    renter_type: str,
    user: User,
    starts_at: datetime,
    ends_at: datetime,
    addons_req: list[AddonSelection],
    lock_and_decrement_stock: bool = False,
    expected_quote_hash: str | None = None,
) -> PriceQuoteResult:
    """Compute exact integer-paise booking quote and optionally lock/decrement add-on stock."""
    starts_utc = ensure_utc(starts_at)
    ends_utc = ensure_utc(ends_at)
    duration_hours = max(0.0, (ends_utc - starts_utc).total_seconds() / 3600.0)
    hours_ceil = max(1, math.ceil(duration_hours))

    # Merge duplicate addon selections safely and sort deterministically by UUID to avoid deadlocks
    merged_qty: dict[uuid.UUID, int] = {}
    for item in addons_req:
        if item.qty > 0:
            merged_qty[item.addon_id] = merged_qty.get(item.addon_id, 0) + item.qty

    addon_lines: list[dict[str, Any]] = []
    addons_total_paise = 0
    pending_stock_decrements: list[tuple[Addon, int]] = []

    if merged_qty:
        sorted_ids = sorted(merged_qty.keys())
        addon_stmt = select(Addon).where(Addon.id.in_(sorted_ids), Addon.archived_at.is_(None))
        if lock_and_decrement_stock:
            addon_stmt = addon_stmt.order_by(Addon.id.asc()).with_for_update()
        addon_rows = {a.id: a for a in (await db.execute(addon_stmt)).scalars().all()}

        va_rows = {
            va.addon_id: va
            for va in (
                await db.execute(
                    select(VenueAddon).where(
                        VenueAddon.venue_id == venue.id,
                        VenueAddon.addon_id.in_(sorted_ids),
                    )
                )
            )
            .scalars()
            .all()
        }

        for addon_id in sorted_ids:
            qty = merged_qty[addon_id]
            addon = addon_rows.get(addon_id)
            if addon is None or not addon.is_active:
                raise AppError(
                    ErrorCode.ADDON_STOCK,
                    f"Requested add-on '{addon_id}' is unavailable.",
                    details={"addon_id": str(addon_id)},
                    status_code=status.HTTP_409_CONFLICT,
                )
            va = va_rows.get(addon_id)
            max_allowed = va.max_qty_override if (va and va.max_qty_override is not None) else addon.max_qty
            if qty < addon.min_qty or qty > max_allowed:
                raise AppError(
                    ErrorCode.ADDON_STOCK,
                    f"Quantity for '{addon.name}' must be between {addon.min_qty} and {max_allowed}.",
                    details={
                        "addon_id": str(addon_id),
                        "min_qty": addon.min_qty,
                        "max_qty": max_allowed,
                        "requested_qty": qty,
                    },
                    status_code=status.HTTP_409_CONFLICT,
                )
            if addon.stock is not None and qty > addon.stock:
                raise AppError(
                    ErrorCode.ADDON_STOCK,
                    f"Insufficient stock for '{addon.name}' ({addon.stock} remaining).",
                    details={
                        "addon_id": str(addon_id),
                        "available_stock": addon.stock,
                        "requested_qty": qty,
                    },
                    status_code=status.HTTP_409_CONFLICT,
                )

            if lock_and_decrement_stock and addon.stock is not None:
                pending_stock_decrements.append((addon, qty))

            if va and va.is_included:
                unit_price = 0
            elif va and va.price_override_paise is not None:
                unit_price = int(va.price_override_paise)
            else:
                unit_price = int(addon.price_paise)

            multiplier = qty * hours_ceil if addon.unit == "hour" else qty
            line_total = multiplier * unit_price
            addons_total_paise += line_total
            addon_lines.append(
                {
                    "addon_id": str(addon.id),
                    "addon_name_snapshot": addon.name,
                    "unit": addon.unit,
                    "qty": qty,
                    "unit_price_paise": unit_price,
                    "total_paise": line_total,
                }
            )

    if renter_type == RenterCategory.INTERNAL.value:
        quote_hash = compute_quote_hash(
            venue_id=venue.id,
            starts_at=starts_utc,
            ends_at=ends_utc,
            renter_type=renter_type,
            addon_lines=addon_lines,
            taxable_subtotal_paise=0,
            tax_paise=0,
            deposit_paise=0,
            total_paise=0,
        )
        return _finalize_quote_result(
            PriceQuoteResult(
                rental_paise=0,
                surcharge_paise=0,
                addons_total_paise=0,
                cleaning_paise=0,
                discount_paise=0,
                taxable_subtotal_paise=0,
                tax_paise=0,
                cgst_paise=0,
                sgst_paise=0,
                igst_paise=0,
                deposit_paise=0,
                total_paise=0,
                quote_hash=quote_hash,
                addon_lines=addon_lines,
                snapshot={
                    "is_internal": True,
                    "rental_paise": 0,
                    "surcharge_paise": 0,
                    "addons_total_paise": 0,
                    "cleaning_paise": 0,
                    "discount_paise": 0,
                    "taxable_subtotal_paise": 0,
                    "tax_paise": 0,
                    "cgst_paise": 0,
                    "sgst_paise": 0,
                    "igst_paise": 0,
                    "deposit_paise": 0,
                    "total_paise": 0,
                    "quote_hash": quote_hash,
                    "currency": "INR",
                },
            ),
            expected_quote_hash=expected_quote_hash,
            pending_stock_decrements=pending_stock_decrements,
        )

    external_res = await _try_external_pricing_service(
        db,
        redis,
        venue=venue,
        renter_type=renter_type,
        user=user,
        starts_at=starts_utc,
        ends_at=ends_utc,
        addons_req=addons_req,
    )
    if external_res is not None:
        return _finalize_quote_result(
            external_res,
            expected_quote_hash=expected_quote_hash,
            pending_stock_decrements=pending_stock_decrements,
        )

    rate_card = (
        await db.execute(
            select(RateCard).where(
                RateCard.venue_id == venue.id,
                RateCard.renter_category == renter_type,
                RateCard.is_active.is_(True),
                RateCard.archived_at.is_(None),
            )
        )
    ).scalar_one_or_none()

    rental_paise, rate_tier_used = _compute_rental_paise(rate_card, duration_hours)
    surcharge_paise = 0
    if rate_card and rate_card.weekend_rule and _is_weekend_range(starts_utc, ends_utc):
        pct = rate_card.weekend_rule.get("surcharge_percent", 0)
        if pct:
            surcharge_paise += _percent_paise(rental_paise, pct)

    cleaning_paise = int(venue.cleaning_fee_paise or 0)
    discount_paise = 0

    rules = list(
        (
            await db.execute(
                select(PricingRule)
                .where(PricingRule.is_active.is_(True), PricingRule.archived_at.is_(None))
                .order_by(PricingRule.priority.asc())
            )
        )
        .scalars()
        .all()
    )
    for rule in rules:
        if rule.venue_id is not None and rule.venue_id != venue.id:
            continue
        if rule.renter_category is not None and rule.renter_category != renter_type:
            continue
        cfg = rule.config or {}
        if rule.type == PricingRuleType.DISCOUNT.value:
            pct = cfg.get("percent")
            flat = cfg.get("flat_paise")
            if pct:
                discount_paise += _percent_paise(rental_paise, pct)
            if flat:
                discount_paise += int(flat)
        elif rule.type == PricingRuleType.SURCHARGE.value:
            pct = cfg.get("percent")
            flat = cfg.get("flat_paise")
            if pct:
                surcharge_paise += _percent_paise(rental_paise, pct)
            if flat:
                surcharge_paise += int(flat)
        elif rule.type == PricingRuleType.CLEANING.value and cfg.get("flat_paise") is not None:
            cleaning_paise = int(cfg["flat_paise"])

    taxable_subtotal_paise = max(
        0, rental_paise + surcharge_paise + addons_total_paise + cleaning_paise - discount_paise
    )

    tax_cfg = await settings_service.get_setting_value(db, redis, "tax.config")
    gst_enabled = bool(tax_cfg.get("gst_enabled", True))
    price_entry_mode = str(tax_cfg.get("price_entry_mode", TaxPriceEntryMode.EXCLUSIVE.value))
    inst_state = str(tax_cfg.get("state_code", "29"))
    split_cgst_sgst = bool(tax_cfg.get("split_cgst_sgst_when_same_state", True))
    rounding_mode = str(tax_cfg.get("rounding", TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL.value))

    line_rates: dict[str, int] = {"rental": 18, "addons": 18, "cleaning": 18}
    for line in tax_cfg.get("lines", []):
        if isinstance(line, dict) and "key" in line and "rate_percent" in line:
            line_rates[str(line["key"])] = int(line["rate_percent"])

    profile = (
        await db.execute(select(Profile).where(Profile.user_id == user.id))
    ).scalar_one_or_none()
    billing_state = profile.billing_state_code if profile and profile.billing_state_code else inst_state
    same_state = billing_state == inst_state

    tax_paise = 0
    if gst_enabled and taxable_subtotal_paise > 0:
        rental_base = max(0, rental_paise + surcharge_paise - discount_paise)
        if price_entry_mode == TaxPriceEntryMode.EXCLUSIVE.value:
            tax_rental = _percent_paise(rental_base, line_rates.get("rental", 18))
            tax_addons = _percent_paise(addons_total_paise, line_rates.get("addons", 18))
            tax_cleaning = _percent_paise(cleaning_paise, line_rates.get("cleaning", 18))
            raw_tax = tax_rental + tax_addons + tax_cleaning
            if rounding_mode == TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL.value:
                rounded_after_tax = round_nearest_rupee_paise(taxable_subtotal_paise + raw_tax)
                tax_paise = max(0, rounded_after_tax - taxable_subtotal_paise)
            else:
                tax_paise = raw_tax
        else:
            avg_rate = Decimal(line_rates.get("rental", 18))
            divisor = Decimal(100) + avg_rate
            extracted_base = int(
                ((Decimal(taxable_subtotal_paise) * Decimal(100)) / divisor).quantize(
                    Decimal("1"), rounding=ROUND_HALF_UP
                )
            )
            tax_paise = max(0, taxable_subtotal_paise - extracted_base)
            taxable_subtotal_paise = extracted_base

    if same_state and split_cgst_sgst:
        cgst_paise = tax_paise // 2
        sgst_paise = tax_paise - cgst_paise
        igst_paise = 0
    else:
        cgst_paise = 0
        sgst_paise = 0
        igst_paise = tax_paise

    # Security deposit (never taxed)
    global_deposit = await settings_service.get_setting_value(db, redis, "deposit.policy")
    deposit_cfg = venue.deposit_override or global_deposit
    deposit_paise = 0
    if deposit_cfg and bool(deposit_cfg.get("enabled", True)) and (
        rental_paise > 0 or addons_total_paise > 0 or cleaning_paise > 0 or rate_card is not None
    ):
        dep_mode = str(deposit_cfg.get("mode", DepositMode.FIXED.value))
        if dep_mode == DepositMode.FIXED.value or dep_mode == DepositMode.PER_VENUE.value:
            base_dep = int(deposit_cfg.get("fixed_paise", 500_000))
        else:
            pct = int(deposit_cfg.get("percent", 10))
            base_dep = _percent_paise(rental_paise, pct)
            min_p = int(deposit_cfg.get("min_paise", 0))
            max_p = int(deposit_cfg.get("max_paise", base_dep))
            base_dep = max(min_p, min(max_p, base_dep))
        by_type = deposit_cfg.get("by_renter_type") or {}
        mult = float(by_type.get(renter_type, 1.0))
        deposit_paise = int(
            (Decimal(base_dep) * Decimal(str(mult))).quantize(Decimal("1"), rounding=ROUND_HALF_UP)
        )

    total_paise = taxable_subtotal_paise + tax_paise + deposit_paise
    quote_hash = compute_quote_hash(
        venue_id=venue.id,
        starts_at=starts_utc,
        ends_at=ends_utc,
        renter_type=renter_type,
        addon_lines=addon_lines,
        taxable_subtotal_paise=taxable_subtotal_paise,
        tax_paise=tax_paise,
        deposit_paise=deposit_paise,
        total_paise=total_paise,
    )

    snapshot = {
        "rate_tier": rate_tier_used,
        "rental_paise": rental_paise,
        "surcharge_paise": surcharge_paise,
        "addons_total_paise": addons_total_paise,
        "cleaning_paise": cleaning_paise,
        "discount_paise": discount_paise,
        "taxable_subtotal_paise": taxable_subtotal_paise,
        "tax_paise": tax_paise,
        "cgst_paise": cgst_paise,
        "sgst_paise": sgst_paise,
        "igst_paise": igst_paise,
        "deposit_paise": deposit_paise,
        "total_paise": total_paise,
        "quote_hash": quote_hash,
        "currency": "INR",
        "gst_enabled": gst_enabled,
        "price_entry_mode": price_entry_mode,
    }
    return _finalize_quote_result(
        PriceQuoteResult(
            rental_paise=rental_paise,
            surcharge_paise=surcharge_paise,
            addons_total_paise=addons_total_paise,
            cleaning_paise=cleaning_paise,
            discount_paise=discount_paise,
            taxable_subtotal_paise=taxable_subtotal_paise,
            tax_paise=tax_paise,
            cgst_paise=cgst_paise,
            sgst_paise=sgst_paise,
            igst_paise=igst_paise,
            deposit_paise=deposit_paise,
            total_paise=total_paise,
            quote_hash=quote_hash,
            addon_lines=addon_lines,
            snapshot=snapshot,
        ),
        expected_quote_hash=expected_quote_hash,
        pending_stock_decrements=pending_stock_decrements,
    )


def _finalize_quote_result(
    result: PriceQuoteResult,
    *,
    expected_quote_hash: str | None,
    pending_stock_decrements: list[tuple[Addon, int]],
) -> PriceQuoteResult:
    """Validate optional quote_hash before committing locked add-on stock decrements."""
    if expected_quote_hash and expected_quote_hash != result.quote_hash:
        raise AppError(
            ErrorCode.PRICE_CHANGED,
            "Venue or add-on pricing changed since your quote. Please review the updated price.",
            details={
                "expected_quote_hash": expected_quote_hash,
                "current_quote_hash": result.quote_hash,
                "total_paise": result.total_paise,
                "price_snapshot": result.snapshot,
            },
            status_code=status.HTTP_409_CONFLICT,
        )
    for addon, qty in pending_stock_decrements:
        if addon.stock is not None:
            addon.stock -= qty
    return result


async def restock_booking_addons(db: AsyncSession, booking_id: uuid.UUID) -> None:
    """Restore stock quantities once for add-ons previously deducted by a booking."""
    booking_row = (
        await db.execute(select(Booking).where(Booking.id == booking_id))
    ).scalar_one_or_none()
    if booking_row is not None:
        details = dict(booking_row.event_details or {})
        if details.get("stock_committed") is False:
            return
        details["stock_committed"] = False
        booking_row.event_details = details

    booking_addons = list(
        (
            await db.execute(
                select(BookingAddon)
                .where(BookingAddon.booking_id == booking_id)
                .order_by(BookingAddon.addon_id.asc())
            )
        )
        .scalars()
        .all()
    )
    if not booking_addons:
        return

    addon_ids = sorted({ba.addon_id for ba in booking_addons})
    addons = {
        a.id: a
        for a in (
            await db.execute(
                select(Addon)
                .where(Addon.id.in_(addon_ids))
                .order_by(Addon.id.asc())
                .with_for_update()
            )
        )
        .scalars()
        .all()
    }
    for ba in booking_addons:
        addon = addons.get(ba.addon_id)
        if addon is not None and addon.stock is not None:
            addon.stock += ba.qty


async def get_booking_payment_totals(
    db: AsyncSession,
    booking_id: uuid.UUID,
) -> tuple[int, int, Payment | None]:
    """Return (captured_paise, already_refunded_paise, latest_captured_payment)."""
    payments = list(
        (
            await db.execute(
                select(Payment)
                .where(
                    Payment.booking_id == booking_id,
                    Payment.status.in_(
                        [
                            PaymentStatus.CAPTURED.value,
                            PaymentStatus.PARTIALLY_REFUNDED.value,
                            PaymentStatus.REFUNDED.value,
                        ]
                    ),
                )
                .order_by(Payment.created_at.desc())
            )
        )
        .scalars()
        .all()
    )
    captured_paise = sum(int(p.amount_paise) for p in payments)
    refunds = list(
        (
            await db.execute(
                select(Refund).where(
                    Refund.booking_id == booking_id,
                    Refund.status != RefundStatus.FAILED.value,
                )
            )
        )
        .scalars()
        .all()
    )
    refunded_paise = sum(int(r.amount_paise) for r in refunds)
    latest_refundable = next(
        (
            p
            for p in payments
            if p.status in {PaymentStatus.CAPTURED.value, PaymentStatus.PARTIALLY_REFUNDED.value}
        ),
        None,
    )
    return captured_paise, refunded_paise, latest_refundable


async def execute_refund(
    db: AsyncSession,
    adapters: AdapterRegistry,
    *,
    booking: Booking,
    amount_paise: int,
    reason: str,
    initiated_by: uuid.UUID | None,
    release_deposit: bool = False,
    redis: Redis | None = None,
) -> Refund | None:
    """Issue a refund through A04 payments service if available or directly via PaymentProviderAdapter."""
    if amount_paise <= 0:
        return None

    # Try A04 payments service compatibility helper if available
    try:
        pay_mod = importlib.import_module("app.modules.payments.service")
        refund_fn = getattr(pay_mod, "issue_refund", None)
        if refund_fn is not None:
            res = await refund_fn(
                db,
                adapters=adapters,
                booking_id=booking.id,
                amount_paise=amount_paise,
                reason=reason,
                initiated_by=initiated_by,
                redis=redis,
            )
            if isinstance(res, Refund):
                if release_deposit:
                    dep = (
                        await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
                    ).scalar_one_or_none()
                    if dep is not None and dep.status == DepositStatus.HELD.value:
                        dep.status = DepositStatus.RELEASED.value
                        dep.released_amount_paise = dep.amount_paise
                        dep.released_by = initiated_by
                        dep.released_at = utc_now()
                        dep.refund_id = res.id
                return res
    except ModuleNotFoundError:
        pass
    except Exception:
        logger.debug("external_payments_refund_fallback", booking_id=str(booking.id))

    captured_paise, refunded_paise, payment = await get_booking_payment_totals(db, booking.id)
    if payment is None:
        return None

    refundable_cap = max(0, captured_paise - refunded_paise)
    effective_amount = min(amount_paise, refundable_cap)
    if effective_amount <= 0:
        return None

    provider_res = await adapters.payment.create_refund(
        payment_id=payment.razorpay_payment_id or f"pay_mock_{payment.id.hex[:12]}",
        amount_paise=effective_amount,
        notes={"booking_id": str(booking.id), "reference": booking.reference, "reason": reason},
    )

    now = utc_now()
    refund = Refund(
        payment_id=payment.id,
        booking_id=booking.id,
        razorpay_refund_id=provider_res.refund_id,
        amount_paise=effective_amount,
        reason=reason,
        status=RefundStatus.PROCESSED.value
        if provider_res.status == "processed"
        else RefundStatus.PENDING.value,
        initiated_by=initiated_by,
        processed_at=now if provider_res.status == "processed" else None,
    )
    db.add(refund)
    await db.flush()

    new_total_refunded = refunded_paise + effective_amount
    payment.status = (
        PaymentStatus.REFUNDED.value
        if new_total_refunded >= captured_paise
        else PaymentStatus.PARTIALLY_REFUNDED.value
    )

    if release_deposit:
        dep = (
            await db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
        ).scalar_one_or_none()
        if dep is not None and dep.status == DepositStatus.HELD.value:
            dep.status = DepositStatus.RELEASED.value
            dep.released_amount_paise = dep.amount_paise
            dep.released_by = initiated_by
            dep.released_at = now
            dep.refund_id = refund.id

    return refund


async def _build_booking_notification_context(
    db: AsyncSession,
    *,
    booking_id: uuid.UUID | None,
    user_id: uuid.UUID | None,
    event: NotificationEvent,
    subject: str,
    body: str,
    extra_context: dict[str, Any] | None = None,
) -> tuple[dict[str, Any], uuid.UUID | None]:
    """Build enriched notification template context for booking lifecycle events."""
    from app.core.money import format_inr
    from app.core.time import format_ist_display

    settings = get_settings()
    base_url = settings.public_base_url.rstrip("/")

    ctx: dict[str, Any] = {
        "subject": subject,
        "body": body,
        "reason": body,
        "pay_link": "",
        "action_url": f"{base_url}/bookings",
        "refund_amount": "",
        "venue": "",
        "date": "",
        "booking_ref": "",
        "renter_name": "",
        "amount": "",
    }
    venue_id: uuid.UUID | None = None
    renter_id = user_id

    if booking_id is not None:
        b_row = (
            await db.execute(
                select(Booking, Venue.id, Venue.name)
                .join(Venue, Venue.id == Booking.venue_id)
                .where(Booking.id == booking_id)
            )
        ).first()
        if b_row is not None:
            bk, v_id, v_name = b_row[0], b_row[1], str(b_row[2])
            venue_id = v_id
            renter_id = bk.user_id
            is_staff_ev = event in {
                NotificationEvent.REQUEST_RECEIVED_STAFF,
                NotificationEvent.REQUEST_WAITING_TOO_LONG,
                NotificationEvent.CALLBACK_REQUESTED,
            }
            action_url = (
                f"{base_url}/staff/bookings/{bk.id}"
                if is_staff_ev
                else f"{base_url}/bookings/{bk.id}"
            )
            pay_link = f"{base_url}/bookings/{bk.id}?pay=1"
            refund_total_paise = sum(
                int(r.amount_paise)
                for r in (
                    await db.execute(
                        select(Refund).where(
                            Refund.booking_id == bk.id,
                            Refund.status != RefundStatus.FAILED.value,
                        )
                    )
                )
                .scalars()
                .all()
            )
            ctx.update(
                {
                    "booking_ref": bk.reference,
                    "venue": v_name,
                    "date": f"{format_ist_display(bk.starts_at)} – {format_ist_display(bk.ends_at)}",
                    "amount": format_inr(bk.total_paise),
                    "deadline": (
                        format_ist_display(bk.payment_deadline) if bk.payment_deadline else ""
                    ),
                    "conditions": "; ".join(str(c) for c in (bk.conditions or [])),
                    "action_url": action_url,
                    "pay_link": pay_link,
                    "refund_amount": format_inr(refund_total_paise) if refund_total_paise > 0 else "",
                }
            )

    if renter_id is not None:
        renter_name = (
            await db.execute(select(User.name).where(User.id == renter_id))
        ).scalar_one_or_none()
        if renter_name:
            ctx["renter_name"] = str(renter_name)

    if extra_context:
        for k, v in extra_context.items():
            if v is not None:
                ctx[k] = v

    return ctx, venue_id


_WS_RE = re.compile(r"\s+")
_FENCE_RE = re.compile(r"```(?:json)?\s*([\s\S]*?)```", re.IGNORECASE)
_KEYWORD_PATTERNS: tuple[tuple[str, str], ...] = (
    (r"\brobot(?:ics|s)?\b", "Robotics"),
    (r"\b(?:cloud|kubernetes|k8s|devops|docker)\b", "Cloud Workshop"),
    (r"\bbadminton\b", "Badminton"),
    (r"\bhackathon\b", "Hackathon"),
    (r"\b(?:handloom|craft)\b", "Handloom"),
    (r"\bphotography\b", "Photography"),
    (r"\brotary\b", "Board Review"),
    (r"\b(?:healthcare|ai|ml|machine learning|llm)\b", "AI Seminar"),
    (r"\bembedded\b", "Embedded"),
    (r"\b(?:architectur|design showcase|showcase)\b", "Showcase"),
    (r"\b(?:concert|music|cultural)\b", "Cultural"),
    (r"\b(?:conclave|leadership|summit)\b", "Conclave"),
    (r"\b(?:advisory|strategy|board)\b", "Advisory"),
    (r"\bieee\b", "IEEE Event"),
    (r"\bconvocation\b", "Convocation"),
)
_EVENT_TYPE_KEYWORDS: dict[str, str] = {
    "sports": "Sports",
    "exhibition": "Showcase",
    "conference": "Conference",
    "cultural": "Cultural",
    "meeting": "Meeting",
    "seminar": "Seminar",
    "workshop": "Workshop",
}
_KEYWORD_STOPWORDS: frozenset[str] = frozenset(
    {"the", "and", "for", "of", "at", "in", "on", "to", "a", "an", "by", "with", "annual", "south", "india"}
)


def _clean_single_line(raw: str | None) -> str:
    return _WS_RE.sub(" ", str(raw or "")).strip()


def _truncate_word_safe(text: str, max_len: int) -> str:
    cleaned = _clean_single_line(text)
    if len(cleaned) <= max_len:
        return cleaned
    if max_len <= 3:
        return cleaned[:max_len]
    cutoff = max_len - 3
    head = cleaned[:cutoff].rstrip(" ,;:-")
    if " " in head:
        word_head = head.rsplit(" ", 1)[0].rstrip(" ,;:-")
        if len(word_head) >= max(8, cutoff // 2):
            head = word_head
    return f"{head}..."


def derive_booking_ai_summary_and_keyword(
    event_details: dict[str, Any] | None,
    *,
    venue_name: str | None = None,
    attendees: int = 0,
    organisation: str | None = None,
    reference: str | None = None,
) -> tuple[str, str]:
    """Deterministically derive concise (ai_summary <=110 chars, 1-2 word ai_keyword)."""
    ed = event_details or {}
    existing_summary = _clean_single_line(str(ed.get("ai_summary") or ""))
    existing_keyword = _clean_single_line(str(ed.get("ai_keyword") or ""))

    title = _clean_single_line(str(ed.get("title") or ed.get("event_name") or ""))
    purpose_raw = _clean_single_line(str(ed.get("purpose") or ed.get("description") or ""))
    event_type = _clean_single_line(str(ed.get("event_type") or ed.get("category") or ""))
    org = (
        _clean_single_line(str(ed.get("billing_name") or ed.get("organisation") or ""))
        or _clean_single_line(organisation)
    )

    if existing_keyword:
        keyword = " ".join(existing_keyword.split()[:2])[:24].strip()
    else:
        haystack = f"{title} {purpose_raw} {event_type}".lower()
        keyword = ""
        for pat, label in _KEYWORD_PATTERNS:
            if re.search(pat, haystack):
                keyword = label
                break
        if not keyword and event_type:
            keyword = _EVENT_TYPE_KEYWORDS.get(event_type.lower(), "")
        if not keyword and title:
            words = [
                w.strip("()[].,:-")
                for w in title.split()
                if w.strip("()[].,:-").lower() not in _KEYWORD_STOPWORDS and len(w.strip("()[].,:-")) >= 2
            ]
            if words:
                keyword = " ".join(words[:2])[:24].strip()
        if not keyword:
            keyword = "Campus Event"

    if existing_summary:
        summary = _truncate_word_safe(existing_summary, 110)
        return summary, keyword

    # Ignore boilerplate purpose that just repeats the title verbatim
    title_low = title.lower()
    purpose_clean = purpose_raw
    if purpose_clean and (
        purpose_clean.lower() == title_low
        or (title_low and purpose_clean.lower() == f"institutional community event: {title_low}")
    ):
        purpose_clean = ""

    subject = purpose_clean or title or _clean_single_line(reference) or "Campus event"
    short_subject = title or subject

    candidates: list[str] = []
    if attendees > 0 and org:
        candidates.append(f"{attendees} guests · {subject} by {org}")
        if short_subject != subject:
            candidates.append(f"{attendees} guests · {short_subject} by {org}")
    if attendees > 0 and venue_name:
        candidates.append(f"{attendees} guests · {short_subject} at {venue_name}")
    if org:
        candidates.append(f"{subject} by {org}")
        if short_subject != subject:
            candidates.append(f"{short_subject} by {org}")
    if attendees > 0:
        candidates.append(f"{attendees} guests · {short_subject}")
    candidates.append(subject)

    chosen = next((c for c in candidates if len(c) <= 110), "")
    summary = chosen or _truncate_word_safe(candidates[0], 110)
    return summary, keyword


async def enrich_event_details_with_ai_summary(
    db: AsyncSession,
    redis: Redis | None,
    adapters: AdapterRegistry | None,
    *,
    event_details: dict[str, Any] | None,
    venue_name: str | None = None,
    attendees: int = 0,
    organisation: str | None = None,
    user_id: uuid.UUID | None = None,
    reference: str | None = None,
) -> dict[str, Any]:
    """Populate `ai_summary` (<=110 chars) and `ai_keyword` via Groq (<=2.5s) or instant fallback."""
    ed = dict(event_details or {})
    if _clean_single_line(str(ed.get("ai_summary") or "")) and _clean_single_line(
        str(ed.get("ai_keyword") or "")
    ):
        return ed

    org = (
        _clean_single_line(str(ed.get("billing_name") or ed.get("organisation") or ""))
        or _clean_single_line(organisation)
    )
    if not org and user_id is not None:
        prof_org = (
            await db.execute(select(Profile.organisation).where(Profile.user_id == user_id))
        ).scalar_one_or_none()
        org = _clean_single_line(prof_org)

    ai_enabled = True
    if redis is not None:
        try:
            ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
        except Exception:
            ai_enabled = True

    llm_adapter = getattr(adapters, "llm", None) if adapters is not None else None
    if ai_enabled and llm_adapter is not None and not isinstance(llm_adapter, NoneLLMAdapter):
        from app.modules.customiser.redaction import sanitize_for_llm

        safe_payload = {
            "title": sanitize_for_llm(str(ed.get("title") or ed.get("event_name") or "")),
            "event_type": sanitize_for_llm(str(ed.get("event_type") or "")),
            "purpose": sanitize_for_llm(str(ed.get("purpose") or ed.get("description") or "")),
            "organisation": sanitize_for_llm(org),
            "venue": sanitize_for_llm(venue_name or ""),
            "attendees": int(attendees or 0),
        }
        sys_prompt = (
            "Generate a strict JSON object with exactly two string keys: "
            '{"keyword": "<1-2 word topic tag max 20 chars>", '
            '"summary": "<concise single-line executive summary max 110 chars>"} '
            "for a college Principal reviewing a campus venue booking request. "
            "Use ONLY provided facts. No markdown, no emojis, no newlines."
        )
        try:
            resp = await asyncio.wait_for(
                llm_adapter.complete(
                    system_prompt=sys_prompt,
                    user_prompt=json.dumps(safe_payload, ensure_ascii=True),
                    max_tokens=90,
                ),
                timeout=2.2,
            )
            if resp is not None and resp.text:
                raw_txt = resp.text.strip()
                m = _FENCE_RE.search(raw_txt)
                if m:
                    raw_txt = m.group(1).strip()
                parsed = json.loads(raw_txt)
                if isinstance(parsed, dict):
                    kw = _clean_single_line(str(parsed.get("keyword") or ""))
                    sm = _clean_single_line(str(parsed.get("summary") or ""))
                    if kw and not _clean_single_line(str(ed.get("ai_keyword") or "")):
                        ed["ai_keyword"] = " ".join(kw.split()[:2])[:24].strip()
                    if sm and not _clean_single_line(str(ed.get("ai_summary") or "")):
                        ed["ai_summary"] = _truncate_word_safe(sm, 110)
        except Exception as exc:
            logger.warning("booking_ai_summary_fallback", error=str(exc)[:200])

    det_summary, det_keyword = derive_booking_ai_summary_and_keyword(
        ed,
        venue_name=venue_name,
        attendees=attendees,
        organisation=org,
        reference=reference,
    )
    if not _clean_single_line(str(ed.get("ai_summary") or "")):
        ed["ai_summary"] = det_summary
    if not _clean_single_line(str(ed.get("ai_keyword") or "")):
        ed["ai_keyword"] = det_keyword
    return ed


async def dispatch_hod_alert_for_booking(
    db: AsyncSession,
    adapters: AdapterRegistry,
    redis: Redis | None,
    *,
    booking: Booking,
    venue: Venue,
    renter: User | None,
    event: NotificationEvent | str,
    status_label: str,
    amount_paise: int | None = None,
    payer_org: str | None = None,
) -> NotificationLog | None:
    """Best-effort role-routed SMS alert dispatch without breaking booking transactions."""
    try:
        notif_mod = importlib.import_module("app.modules.notifications.service")
        routed_fn = getattr(notif_mod, "dispatch_role_routed_sms_alerts", None)
        if routed_fn is not None:
            res = await routed_fn(
                db,
                adapters,
                redis,
                get_settings(),
                booking=booking,
                venue=venue,
                renter=renter,
                event=event,
                status_label=status_label,
                amount_paise=amount_paise,
                payer_org=payer_org,
            )
            if isinstance(res, list):
                return res[0] if res and isinstance(res[0], NotificationLog) else None
            return res if isinstance(res, NotificationLog) else None
        fn = getattr(notif_mod, "dispatch_hod_sms_alert", None)
        if fn is None:
            return None
        res = await fn(
            db,
            adapters,
            redis,
            get_settings(),
            booking=booking,
            venue=venue,
            renter=renter,
            event=event,
            status_label=status_label,
        )
        return res if isinstance(res, NotificationLog) else None
    except Exception:
        logger.warning("hod_sms_alert_failed", booking_id=str(booking.id), notif_event=str(event))
        return None


async def enqueue_booking_notification(
    db: AsyncSession,
    adapters: AdapterRegistry,
    redis: Redis | None,
    *,
    user_id: uuid.UUID | None,
    booking_id: uuid.UUID | None,
    event: NotificationEvent,
    recipient_email: str | None,
    recipient_phone: str | None = None,
    subject: str,
    body: str,
    delay_seconds: int = 0,
    cancel_token_id: str | None = None,
    context: dict[str, Any] | None = None,
    target_roles: list[str] | None = None,
    hod_status_label: str | None = None,
) -> NotificationLog:
    """Create NotificationLog record and deliver immediately or defer for undo cancellation."""
    recipient = recipient_email or recipient_phone or (f"user:{user_id}" if user_id else "staff")
    ctx, venue_id = await _build_booking_notification_context(
        db,
        booking_id=booking_id,
        user_id=user_id,
        event=event,
        subject=subject,
        body=body,
        extra_context=context,
    )

    # Immediate full multi-channel dispatch via notifications service
    if delay_seconds == 0 and redis is not None:
        try:
            notif_mod = importlib.import_module("app.modules.notifications.service")
            dispatch_fn = getattr(notif_mod, "dispatch_event", None)
            if dispatch_fn is not None:
                res_logs = await dispatch_fn(
                    db,
                    redis,
                    adapters,
                    event=event,
                    user_id=user_id,
                    booking_id=booking_id,
                    venue_id=venue_id,
                    target_roles=target_roles,
                    context=ctx,
                )
                if isinstance(res_logs, list) and res_logs and isinstance(res_logs[0], NotificationLog):
                    return res_logs[0]
        except ModuleNotFoundError:
            pass
        except Exception:
            logger.debug("external_notifications_fallback", notif_event=event.value)

    channels_cfg: dict[str, Any] = {}
    if redis is not None:
        try:
            channels_cfg = await settings_service.get_setting_value(
                db, redis, "notifications.channels_per_event"
            )
        except Exception:
            channels_cfg = {}

    ev_channels = channels_cfg.get(event.value, {"email": True, "in_app": True, "push": True, "sms": False})
    primary_channel = NotificationChannel.EMAIL.value if (recipient_email and ev_channels.get("email", True)) else NotificationChannel.IN_APP.value

    tpl = (
        await db.execute(
            select(NotificationTemplate).where(
                NotificationTemplate.event == event.value,
                NotificationTemplate.channel == primary_channel,
                NotificationTemplate.is_active.is_(True),
            )
        )
    ).scalar_one_or_none()
    rendered_subject = subject or (tpl.subject if tpl and tpl.subject else subject)

    log_entry = NotificationLog(
        user_id=user_id,
        booking_id=booking_id,
        event=event.value,
        channel=primary_channel,
        recipient=recipient,
        subject=rendered_subject,
        body=body,
        status=NotificationDeliveryStatus.QUEUED.value,
        provider_message_id=f"undo:{cancel_token_id}" if cancel_token_id else None,
    )
    db.add(log_entry)
    await db.flush()

    if delay_seconds > 0 and cancel_token_id and redis is not None:
        pending_payload = json.dumps(
            {
                "log_id": str(log_entry.id),
                "user_id": str(user_id) if user_id else None,
                "booking_id": str(booking_id) if booking_id else None,
                "venue_id": str(venue_id) if venue_id else None,
                "event": event.value,
                "recipient_email": recipient_email,
                "recipient_phone": recipient_phone,
                "subject": rendered_subject,
                "body": body,
                "context": ctx,
                "target_roles": target_roles,
                "hod_status_label": hod_status_label,
            }
        )
        await redis.set(
            f"{NOTIF_PENDING_PREFIX}{cancel_token_id}",
            pending_payload,
            ex=max(60, delay_seconds + 300),
        )
        return log_entry

    # Immediate best-effort adapter dispatch (never fails booking transaction)
    if recipient_email and ev_channels.get("email", True):
        try:
            res = await adapters.email.send_email(
                to=recipient_email,
                subject=rendered_subject,
                body_text=body,
            )
            log_entry.status = NotificationDeliveryStatus.SENT.value
            log_entry.provider_message_id = res.message_id
            log_entry.sent_at = utc_now()
        except Exception as exc:
            log_entry.status = NotificationDeliveryStatus.FAILED.value
            log_entry.error_message = str(exc)
    if recipient_phone and ev_channels.get("sms", False):
        try:
            await adapters.sms.send_sms(phone=recipient_phone, message=body)
        except Exception:
            logger.warning("sms_dispatch_failed", notif_event=event.value)

    return log_entry
