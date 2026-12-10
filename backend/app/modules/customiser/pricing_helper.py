"""Deterministic integer-paise venue pricing helper for customiser estimates."""

from dataclasses import dataclass
from datetime import datetime
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from app.core.enums import (
    AddonUnit,
    DepositMode,
    PricingRuleScope,
    PricingRuleType,
    TaxPriceEntryMode,
    TaxRoundingMode,
)
from app.core.models.venues import Addon, PricingRule, RateCard, Venue, VenueAddon
from app.core.money import round_nearest_rupee_paise
from app.core.time import to_ist
from app.modules.customiser.schemas import PriceBreakdownLine


@dataclass(slots=True)
class AddonQuoteInput:
    addon: Addon
    venue_addon: VenueAddon | None
    qty: int


@dataclass(slots=True)
class PriceEstimate:
    rental_paise: int
    surcharge_paise: int
    addons_paise: int
    cleaning_paise: int
    discount_paise: int
    subtotal_paise: int
    tax_paise: int
    deposit_paise: int
    estimated_cost_paise: int
    total_payable_paise: int
    breakdown: list[PriceBreakdownLine]


def _pct_of(amount_paise: int, percent: int | str | Decimal) -> int:
    dec = (Decimal(amount_paise) * Decimal(str(percent))) / Decimal(100)
    return int(dec.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def choose_cheapest_rental_paise(rate_card: RateCard, duration_hours: int) -> tuple[int, str]:
    """Select the cheapest valid rate card combination for the requested duration."""
    hours = max(1, duration_hours)
    candidates: list[tuple[int, str]] = []

    hourly = rate_card.hourly_paise
    half_day = rate_card.half_day_paise
    full_day = rate_card.full_day_paise
    half_h = max(1, rate_card.half_day_hours)
    full_h = max(half_h, rate_card.full_day_hours)

    if hourly is not None:
        candidates.append((hourly * hours, f"Hourly rate ({hours}h)"))

    if half_day is not None:
        if hours <= half_h:
            candidates.append((half_day, f"Half-day rate (up to {half_h}h)"))
        elif hourly is not None:
            extra = hours - half_h
            candidates.append(
                (half_day + extra * hourly, f"Half-day + {extra}h extra")
            )
        else:
            blocks = (hours + half_h - 1) // half_h
            candidates.append((half_day * blocks, f"{blocks}x Half-day rate"))

    if full_day is not None:
        if hours <= full_h:
            candidates.append((full_day, f"Full-day rate (up to {full_h}h)"))
        else:
            days = hours // full_h
            rem = hours % full_h
            if rem == 0:
                candidates.append((full_day * days, f"Full-day rate ({days}d)"))
            else:
                rem_options = [full_day]
                if half_day is not None and rem <= half_h:
                    rem_options.append(half_day)
                if hourly is not None:
                    rem_options.append(hourly * rem)
                candidates.append(
                    (full_day * days + min(rem_options), f"Full-day ({days}d) + remainder ({rem}h)")
                )

    if not candidates:
        return 0, "Base venue rate"

    return min(candidates, key=lambda item: item[0])


def _is_weekend_ist(starts_at: datetime | None) -> bool:
    if starts_at is None:
        return False
    return to_ist(starts_at).weekday() in {5, 6}


def _weekend_surcharge_paise(
    rate_card: RateCard | None,
    rental_paise: int,
    starts_at: datetime | None,
) -> int:
    if rate_card is None or not rate_card.weekend_rule or not _is_weekend_ist(starts_at):
        return 0
    rule = rate_card.weekend_rule
    days = rule.get("days")
    if isinstance(days, list) and starts_at is not None:
        day_abbr = to_ist(starts_at).strftime("%a").lower()
        if day_abbr not in {str(d).lower()[:3] for d in days}:
            return 0
    rule_type = str(rule.get("type", "")).lower()
    if rule.get("flat_paise"):
        return int(rule["flat_paise"])
    if "fixed_paise" in rule or rule_type == "fixed":
        return int(rule.get("value", rule.get("fixed_paise", 0)))
    pct = rule.get("percent") or rule.get("surcharge_percent") or (
        rule.get("value") if rule_type == "percent" else 0
    )
    return _pct_of(rental_paise, str(pct)) if pct else 0


def _peak_surcharge_paise(
    rate_card: RateCard | None,
    rental_paise: int,
    starts_at: datetime | None,
) -> int:
    if rate_card is None or not rate_card.peak_rule or starts_at is None:
        return 0
    rule = rate_card.peak_rule
    ist_dt = to_ist(starts_at)
    months = rule.get("months")
    if isinstance(months, list) and ist_dt.month not in [int(m) for m in months]:
        return 0
    start_hr = rule.get("start_hour")
    end_hr = rule.get("end_hour")
    if start_hr is not None and end_hr is not None and not (int(start_hr) <= ist_dt.hour < int(end_hr)):
        return 0
    rule_type = str(rule.get("type", "")).lower()
    if rule.get("flat_paise"):
        return int(rule["flat_paise"])
    if "fixed_paise" in rule or rule_type == "fixed":
        return int(rule.get("value", rule.get("fixed_paise", 0)))
    pct = rule.get("percent") or rule.get("surcharge_percent") or (
        rule.get("value") if rule_type == "percent" else 0
    )
    return _pct_of(rental_paise, str(pct)) if pct else 0


def _compute_deposit_paise(
    *,
    venue: Venue,
    rental_paise: int,
    renter_category: str,
    deposit_policy: dict[str, Any],
) -> int:
    if renter_category == "internal":
        return 0
    policy = dict(deposit_policy)
    if venue.deposit_override and isinstance(venue.deposit_override, dict):
        policy.update(venue.deposit_override)

    if not policy.get("enabled", True):
        return 0

    mode = str(policy.get("mode", DepositMode.FIXED.value))
    if mode == DepositMode.PER_VENUE.value:
        base = int(policy.get("fixed_paise", 500_000))
    elif mode == DepositMode.PERCENT_OF_RENTAL.value:
        pct = int(policy.get("percent", 10))
        raw = _pct_of(rental_paise, pct)
        min_p = int(policy.get("min_paise", 0))
        max_p = int(policy.get("max_paise", raw))
        base = max(min_p, min(max_p, raw))
    else:
        base = int(policy.get("fixed_paise", 500_000))

    multipliers = policy.get("by_renter_type") or {}
    mult = Decimal(str(multipliers.get(renter_category, 1.0)))
    return int((Decimal(base) * mult).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def estimate_venue_price(
    *,
    venue: Venue,
    rate_card: RateCard | None,
    duration_hours: int,
    renter_category: str,
    starts_at: datetime | None,
    addons: list[AddonQuoteInput],
    pricing_rules: list[PricingRule],
    tax_config: dict[str, Any],
    deposit_policy: dict[str, Any],
) -> PriceEstimate:
    """Calculate exact integer-paise price estimate and breakdown."""
    breakdown: list[PriceBreakdownLine] = []

    if rate_card is not None:
        rental_paise, rental_label = choose_cheapest_rental_paise(rate_card, duration_hours)
    else:
        rental_paise, rental_label = 0, "Rate card not configured"

    breakdown.append(PriceBreakdownLine(key="rental", label=rental_label, amount_paise=rental_paise))

    weekend_surcharge = _weekend_surcharge_paise(rate_card, rental_paise, starts_at)
    if weekend_surcharge > 0:
        breakdown.append(
            PriceBreakdownLine(
                key="weekend_surcharge",
                label="Weekend surcharge",
                amount_paise=weekend_surcharge,
            )
        )

    peak_surcharge = _peak_surcharge_paise(rate_card, rental_paise, starts_at)
    if peak_surcharge > 0:
        breakdown.append(
            PriceBreakdownLine(
                key="peak_surcharge",
                label="Peak hour/season surcharge",
                amount_paise=peak_surcharge,
            )
        )

    addons_paise = 0
    for item in addons:
        if item.qty <= 0:
            continue
        if item.venue_addon and item.venue_addon.is_included is True:
            unit_price = 0
        elif item.venue_addon and item.venue_addon.price_override_paise is not None:
            unit_price = int(item.venue_addon.price_override_paise)
        else:
            unit_price = int(item.addon.price_paise)

        units = item.qty * max(1, duration_hours) if item.addon.unit == AddonUnit.HOUR.value else item.qty
        line_total = unit_price * units
        addons_paise += line_total
        breakdown.append(
            PriceBreakdownLine(
                key=f"addon:{item.addon.slug}",
                label=f"{item.addon.name} x{item.qty}",
                amount_paise=line_total,
            )
        )

    cleaning_paise = int(venue.cleaning_fee_paise or 0)
    if cleaning_paise > 0:
        breakdown.append(
            PriceBreakdownLine(key="cleaning", label="Cleaning charges", amount_paise=cleaning_paise)
        )

    surcharge_paise = weekend_surcharge + peak_surcharge
    discount_paise = 0
    for rule in sorted(pricing_rules, key=lambda r: r.priority):
        if rule.is_active is False:
            continue
        if rule.scope == PricingRuleScope.VENUE.value and rule.venue_id != venue.id:
            continue
        if rule.renter_category and rule.renter_category != renter_category:
            continue
        cfg = rule.config or {}
        rule_val_paise = (
            int(cfg["flat_paise"])
            if cfg.get("flat_paise")
            else (
                int(cfg["fixed_paise"])
                if cfg.get("fixed_paise")
                else _pct_of(rental_paise, str(cfg.get("percent") or cfg.get("value") or 0))
            )
        )
        if rule.type == PricingRuleType.DISCOUNT.value:
            discount_paise += rule_val_paise
        elif rule.type == PricingRuleType.SURCHARGE.value:
            surcharge_paise += rule_val_paise

    if surcharge_paise > (weekend_surcharge + peak_surcharge):
        extra_surcharge = surcharge_paise - (weekend_surcharge + peak_surcharge)
        breakdown.append(
            PriceBreakdownLine(
                key="rule_surcharge",
                label="Additional surcharge",
                amount_paise=extra_surcharge,
            )
        )

    if discount_paise > 0:
        discount_paise = min(discount_paise, rental_paise + surcharge_paise + addons_paise + cleaning_paise)
        breakdown.append(
            PriceBreakdownLine(
                key="discount",
                label="Applicable discount",
                amount_paise=-discount_paise,
            )
        )

    subtotal_paise = max(0, rental_paise + surcharge_paise + addons_paise + cleaning_paise - discount_paise)

    tax_paise = 0
    if tax_config.get("gst_enabled", True) and subtotal_paise > 0:
        line_map: dict[str, dict[str, Any]] = {
            str(line.get("key")): line
            for line in tax_config.get("lines", [])
            if isinstance(line, dict) and line.get("key")
        }
        rental_line = line_map.get("rental", {"rate_percent": 18, "sac": "997212"})
        addons_line = line_map.get("addons", {"rate_percent": 18, "sac": "997319"})
        cleaning_line = line_map.get("cleaning", {"rate_percent": 18, "sac": "998533"})

        rental_taxable = max(0, rental_paise + surcharge_paise - discount_paise)
        price_mode = str(tax_config.get("price_entry_mode", TaxPriceEntryMode.EXCLUSIVE.value))

        def _line_tax(amount: int, rate: int) -> int:
            if amount <= 0 or rate <= 0:
                return 0
            if price_mode == TaxPriceEntryMode.INCLUSIVE.value:
                dec = (Decimal(amount) * Decimal(rate)) / Decimal(100 + rate)
            else:
                dec = (Decimal(amount) * Decimal(rate)) / Decimal(100)
            return int(dec.quantize(Decimal("1"), rounding=ROUND_HALF_UP))

        raw_tax = (
            _line_tax(rental_taxable, int(rental_line.get("rate_percent", 18)))
            + _line_tax(addons_paise, int(addons_line.get("rate_percent", 18)))
            + _line_tax(cleaning_paise, int(cleaning_line.get("rate_percent", 18)))
        )

        rounding_mode = str(tax_config.get("rounding", TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL.value))
        if price_mode == TaxPriceEntryMode.INCLUSIVE.value:
            tax_paise = raw_tax
            subtotal_paise = max(0, subtotal_paise - tax_paise)
        elif rounding_mode == TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL.value:
            rounded_total = round_nearest_rupee_paise(subtotal_paise + raw_tax)
            tax_paise = max(0, rounded_total - subtotal_paise)
        else:
            tax_paise = raw_tax

        if tax_paise > 0:
            breakdown.append(
                PriceBreakdownLine(
                    key="gst",
                    label="GST",
                    amount_paise=tax_paise,
                    sac=str(rental_line.get("sac", "997212")),
                    rate_percent=int(rental_line.get("rate_percent", 18)),
                )
            )

    deposit_paise = _compute_deposit_paise(
        venue=venue,
        rental_paise=rental_paise,
        renter_category=renter_category,
        deposit_policy=deposit_policy,
    )
    if deposit_paise > 0:
        breakdown.append(
            PriceBreakdownLine(
                key="deposit",
                label="Refundable security deposit (non-taxable)",
                amount_paise=deposit_paise,
            )
        )

    estimated_cost_paise = subtotal_paise + tax_paise
    total_payable_paise = estimated_cost_paise + deposit_paise

    return PriceEstimate(
        rental_paise=rental_paise,
        surcharge_paise=surcharge_paise,
        addons_paise=addons_paise,
        cleaning_paise=cleaning_paise,
        discount_paise=discount_paise,
        subtotal_paise=subtotal_paise,
        tax_paise=tax_paise,
        deposit_paise=deposit_paise,
        estimated_cost_paise=estimated_cost_paise,
        total_payable_paise=total_payable_paise,
        breakdown=breakdown,
    )
