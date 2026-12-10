"""Pure-function pricing engine (integer paise, DST-free IST, cheapest block selection, GST & deposit)."""

import hashlib
import json
import math
import uuid
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from app.core.enums import (
    DepositMode,
    PricingRuleScope,
    PricingRuleType,
    RenterCategory,
    TaxPriceEntryMode,
    TaxRoundingMode,
)
from app.core.money import format_inr, round_nearest_rupee_paise
from app.core.time import ensure_utc, to_ist, utc_now
from app.modules.pricing.schemas import (
    CancellationPreviewResponse,
    PriceLine,
    PriceQuote,
    TaxBreakdownLine,
)
from app.modules.settings.schemas import CancellationConfig, DepositPolicyConfig, TaxConfig

_WEEKDAY_KEYS = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")


@dataclass(frozen=True, slots=True)
class VenuePricingInput:
    id: uuid.UUID
    name: str
    slug: str
    cleaning_fee_paise: int = 0
    hours: dict[str, Any] = field(default_factory=dict)
    deposit_override: dict[str, Any] | None = None
    cancellation_override: dict[str, Any] | None = None
    tags: list[str] = field(default_factory=list)


@dataclass(frozen=True, slots=True)
class RateCardInput:
    renter_category: RenterCategory
    hourly_paise: int | None = None
    half_day_paise: int | None = None
    full_day_paise: int | None = None
    half_day_hours: int = 5
    full_day_hours: int = 10
    weekend_rule: dict[str, Any] | None = None
    peak_rule: dict[str, Any] | None = None
    min_hours: int = 1


@dataclass(frozen=True, slots=True)
class AddonPricingInput:
    addon_id: uuid.UUID
    name: str
    unit: str
    qty: int
    unit_price_paise: int
    is_included: bool = False


@dataclass(frozen=True, slots=True)
class PricingRuleInput:
    id: uuid.UUID
    name: str
    scope: str
    venue_id: uuid.UUID | None
    renter_category: str | None
    type: str
    config: dict[str, Any]
    priority: int = 100
    is_active: bool = True


def _round_decimal_paise(val: Decimal) -> int:
    return int(val.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def _is_day_open(hours: dict[str, Any], weekday_key: str) -> bool:
    if not hours:
        return True
    day_cfg = hours.get(weekday_key)
    if not isinstance(day_cfg, dict):
        return True
    return not bool(day_cfg.get("closed", False))


def _collect_ist_dates(start_ist: datetime, end_ist: datetime) -> list[date]:
    start_d = start_ist.date()
    effective_end = end_ist - timedelta(seconds=1) if end_ist.time().hour == 0 and end_ist.time().minute == 0 and end_ist.time().second == 0 and end_ist.date() > start_d else end_ist
    end_d = effective_end.date()
    days: list[date] = []
    cur = start_d
    while cur <= end_d:
        days.append(cur)
        cur += timedelta(days=1)
    return days


def _select_cheapest_single_day_rate(
    rate_card: RateCardInput,
    billable_hours: Decimal,
) -> tuple[int, str, str]:
    """Evaluate valid hourly / half-day / full-day combinations and pick the lowest paise cost."""
    candidates: list[tuple[int, str, str]] = []

    if rate_card.hourly_paise is not None:
        hourly_cost = _round_decimal_paise(Decimal(rate_card.hourly_paise) * billable_hours)
        hours_disp = str(billable_hours.normalize())
        candidates.append(
            (
                hourly_cost,
                "hourly",
                f"{hours_disp} hr(s) at hourly rate {format_inr(rate_card.hourly_paise)}/hr = {format_inr(hourly_cost)}",
            )
        )

    hd_hours = Decimal(rate_card.half_day_hours)
    if rate_card.half_day_paise is not None:
        if billable_hours <= hd_hours:
            candidates.append(
                (
                    rate_card.half_day_paise,
                    "half_day",
                    f"Half-day rate (up to {rate_card.half_day_hours} hrs) = {format_inr(rate_card.half_day_paise)}",
                )
            )
        else:
            blocks = int(math.ceil(billable_hours / hd_hours))
            candidates.append(
                (
                    blocks * rate_card.half_day_paise,
                    f"{blocks}x_half_day",
                    f"{blocks} half-day block(s) at {format_inr(rate_card.half_day_paise)} = {format_inr(blocks * rate_card.half_day_paise)}",
                )
            )
            if rate_card.hourly_paise is not None:
                rem_hours = billable_hours - hd_hours
                extra = _round_decimal_paise(Decimal(rate_card.hourly_paise) * rem_hours)
                combo_cost = rate_card.half_day_paise + extra
                candidates.append(
                    (
                        combo_cost,
                        "half_day_plus_hourly",
                        f"1 half-day ({format_inr(rate_card.half_day_paise)}) + {rem_hours.normalize()} extra hr(s) ({format_inr(extra)}) = {format_inr(combo_cost)}",
                    )
                )

    fd_hours = Decimal(rate_card.full_day_hours)
    if rate_card.full_day_paise is not None:
        if billable_hours <= fd_hours:
            candidates.append(
                (
                    rate_card.full_day_paise,
                    "full_day",
                    f"Full-day rate (up to {rate_card.full_day_hours} hrs) = {format_inr(rate_card.full_day_paise)}",
                )
            )
        else:
            days_blocks = int(math.ceil(billable_hours / fd_hours))
            candidates.append(
                (
                    days_blocks * rate_card.full_day_paise,
                    f"{days_blocks}x_full_day",
                    f"{days_blocks} full-day block(s) at {format_inr(rate_card.full_day_paise)} = {format_inr(days_blocks * rate_card.full_day_paise)}",
                )
            )
            if rate_card.hourly_paise is not None:
                rem_hours = billable_hours - fd_hours
                extra = _round_decimal_paise(Decimal(rate_card.hourly_paise) * rem_hours)
                combo_cost = rate_card.full_day_paise + extra
                candidates.append(
                    (
                        combo_cost,
                        "full_day_plus_hourly",
                        f"1 full-day ({format_inr(rate_card.full_day_paise)}) + {rem_hours.normalize()} extra hr(s) ({format_inr(extra)}) = {format_inr(combo_cost)}",
                    )
                )

    if not candidates:
        raise ValueError("Rate card has no applicable rate configured for this duration.")

    # Tie-breaker favors simpler block tier (full/half) over split
    best = min(candidates, key=lambda item: item[0])
    return best


def _extract_rule_amount(rule: dict[str, Any], base_paise: int) -> tuple[int, str]:
    if not rule:
        return 0, ""
    rule_type = str(rule.get("type", "")).lower()
    if "percent" in rule or "surcharge_percent" in rule or rule_type == "percent":
        pct = Decimal(str(rule.get("value", rule.get("percent", rule.get("surcharge_percent", 0)))))
        amt = _round_decimal_paise(Decimal(base_paise) * pct / Decimal(100))
        return amt, f"{pct.normalize()}%"
    if "fixed_paise" in rule or rule_type == "fixed":
        amt = int(rule.get("value", rule.get("fixed_paise", 0)))
        return amt, format_inr(amt)
    return 0, ""


def _rule_matches(
    rule: PricingRuleInput,
    *,
    venue_id: uuid.UUID,
    renter_category: RenterCategory,
    billable_hours: Decimal,
    operating_days: int,
    ist_start: datetime,
    promo_code: str | None,
) -> bool:
    if not rule.is_active:
        return False
    if rule.scope == PricingRuleScope.VENUE.value and rule.venue_id != venue_id:
        return False
    if rule.scope == PricingRuleScope.CATEGORY.value and rule.renter_category != renter_category.value:
        return False
    if rule.venue_id is not None and rule.venue_id != venue_id:
        return False
    if rule.renter_category is not None and rule.renter_category != renter_category.value:
        return False

    cfg = rule.config
    min_hours = cfg.get("min_duration_hours")
    if min_hours is not None and billable_hours < Decimal(str(min_hours)):
        return False
    min_days = cfg.get("min_duration_days")
    if min_days is not None and operating_days < int(min_days):
        return False

    req_code = cfg.get("code") or cfg.get("promo_code")
    if req_code and (
        not promo_code or promo_code.strip().lower() != str(req_code).strip().lower()
    ):
        return False

    start_date_str = cfg.get("start_date")
    if start_date_str and ist_start.date() < date.fromisoformat(str(start_date_str)):
        return False
    end_date_str = cfg.get("end_date")
    if end_date_str and ist_start.date() > date.fromisoformat(str(end_date_str)):
        return False

    days = cfg.get("days")
    if isinstance(days, list) and days:
        wd = _WEEKDAY_KEYS[ist_start.weekday()]
        if wd not in [str(d).lower() for d in days]:
            return False

    months = cfg.get("months")
    return not (
        isinstance(months, list) and months and ist_start.month not in [int(m) for m in months]
    )


def _resolve_deposit(
    *,
    deposit_policy: DepositPolicyConfig,
    venue: VenuePricingInput,
    renter_category: RenterCategory,
    rental_with_surcharges_paise: int,
    include_deposit: bool,
) -> tuple[int, str | None]:
    if not include_deposit or renter_category == RenterCategory.INTERNAL:
        return 0, None

    policy = (
        DepositPolicyConfig.model_validate(venue.deposit_override)
        if venue.deposit_override
        else deposit_policy
    )
    if not policy.enabled:
        return 0, None

    if policy.mode == DepositMode.FIXED:
        raw_deposit = policy.fixed_paise
        desc = "Fixed refundable security deposit"
    elif policy.mode == DepositMode.PERCENT_OF_RENTAL:
        pct_amt = _round_decimal_paise(
            Decimal(rental_with_surcharges_paise) * Decimal(policy.percent) / Decimal(100)
        )
        raw_deposit = max(policy.min_paise, min(policy.max_paise, pct_amt))
        desc = f"Refundable security deposit ({policy.percent}% of rental, bounded)"
    else:
        raw_deposit = (
            int(venue.deposit_override.get("fixed_paise", policy.fixed_paise))
            if venue.deposit_override
            else policy.fixed_paise
        )
        desc = "Per-venue refundable security deposit"

    mult = Decimal(str(policy.by_renter_type.get(renter_category.value, 1.0)))
    final_deposit = _round_decimal_paise(Decimal(raw_deposit) * mult)
    return final_deposit, desc


def generate_rule_summary(
    *,
    rule_type: str,
    scope: str,
    config: dict[str, Any],
    name: str,
) -> str:
    """Generate a plain-language admin UI summary for a pricing rule."""
    pct = config.get("percent")
    fixed = config.get("fixed_paise")
    val_label = (
        f"{pct}%"
        if pct is not None
        else (format_inr(int(fixed)) if fixed is not None else "configured")
    )
    conditions: list[str] = []
    if config.get("days"):
        conditions.append(f"on {', '.join(str(d).title() for d in config['days'])}")
    if config.get("min_duration_hours") is not None:
        conditions.append(f">= {config['min_duration_hours']} hrs")
    if config.get("min_duration_days") is not None:
        conditions.append(f">= {config['min_duration_days']} days")
    if config.get("code") or config.get("promo_code"):
        conditions.append(f"code {config.get('code') or config.get('promo_code')}")
    cond_suffix = f" ({', '.join(conditions)})" if conditions else ""

    if rule_type == PricingRuleType.DISCOUNT.value:
        return f"{name}: -{val_label}{cond_suffix}"
    if rule_type == PricingRuleType.SURCHARGE.value:
        return f"{name}: +{val_label}{cond_suffix}"
    if rule_type == PricingRuleType.CLEANING.value:
        return f"Cleaning fee ({scope}): {val_label}{cond_suffix}"
    if rule_type == PricingRuleType.DEPOSIT.value:
        return f"Deposit rule ({scope}): {val_label}{cond_suffix}"
    return f"{name} ({rule_type}, {scope}): {val_label}{cond_suffix}"


def calculate_quote(
    *,
    venue: VenuePricingInput,
    rate_card: RateCardInput,
    renter_category: RenterCategory,
    starts_at: datetime,
    ends_at: datetime,
    addons: list[AddonPricingInput],
    pricing_rules: list[PricingRuleInput],
    tax_config: TaxConfig,
    deposit_policy: DepositPolicyConfig,
    customer_state_code: str | None = None,
    promo_code: str | None = None,
    include_deposit: bool = True,
    generated_at: datetime | None = None,
) -> PriceQuote:
    """Pure deterministic pricing calculation in integer paise."""
    start_utc = ensure_utc(starts_at)
    end_utc = ensure_utc(ends_at)
    if end_utc <= start_utc:
        raise ValueError("ends_at must be after starts_at.")

    start_ist = to_ist(start_utc)
    end_ist = to_ist(end_utc)
    duration_seconds = int((end_utc - start_utc).total_seconds())
    duration_minutes = max(1, duration_seconds // 60)
    raw_hours_dec = Decimal(duration_seconds) / Decimal(3600)
    billable_hours = max(Decimal(rate_card.min_hours), raw_hours_dec)

    lines: list[PriceLine] = []
    explanations: list[str] = []

    calendar_days = _collect_ist_dates(start_ist, end_ist)
    is_multi_day = len(calendar_days) > 1 and duration_seconds > 12 * 3600
    operating_dates = [
        d for d in calendar_days if _is_day_open(venue.hours, _WEEKDAY_KEYS[d.weekday()])
    ]
    if not operating_dates:
        operating_dates = calendar_days

    # 1. Rental rate calculation
    if renter_category == RenterCategory.INTERNAL:
        rental_paise = 0
        rate_strategy = "internal_zero"
        explanations.append("Internal booking: venue rental and surcharges waived (₹0).")
        lines.append(
            PriceLine(
                key="rental",
                category="rental",
                label=f"{venue.name} — Internal booking",
                quantity=f"{raw_hours_dec.normalize()} hr(s)",
                unit="hour",
                unit_price_paise=0,
                amount_paise=0,
                taxable=False,
                refundable=False,
            )
        )
    elif is_multi_day and rate_card.full_day_paise is not None:
        num_days = len(operating_dates)
        rental_paise = num_days * rate_card.full_day_paise
        rate_strategy = "multi_day_full_day"
        explanations.append(
            f"Multi-day booking across {num_days} operating day(s) × {format_inr(rate_card.full_day_paise)}/day = {format_inr(rental_paise)}."
        )
        lines.append(
            PriceLine(
                key="rental",
                category="rental",
                label=f"{venue.name} ({num_days} operating days)",
                quantity=str(num_days),
                unit="day",
                unit_price_paise=rate_card.full_day_paise,
                amount_paise=rental_paise,
                taxable=True,
                refundable=False,
            )
        )
    else:
        rental_paise, rate_strategy, strategy_note = _select_cheapest_single_day_rate(
            rate_card, billable_hours
        )
        explanations.append(f"Base rental: {strategy_note} (cheapest valid combination).")
        lines.append(
            PriceLine(
                key="rental",
                category="rental",
                label=f"{venue.name} ({rate_strategy.replace('_', ' ')})",
                quantity=str(billable_hours.normalize()) if rate_strategy == "hourly" else "1",
                unit="hour" if rate_strategy == "hourly" else rate_strategy,
                unit_price_paise=rate_card.hourly_paise if rate_strategy == "hourly" and rate_card.hourly_paise is not None else rental_paise,
                amount_paise=rental_paise,
                taxable=True,
                refundable=False,
            )
        )

    # 2. Add-ons
    addons_paise = 0
    for item in addons:
        if item.qty <= 0:
            continue
        effective_unit_price = 0 if (item.is_included or renter_category == RenterCategory.INTERNAL) else item.unit_price_paise
        if item.unit == "hour":
            line_amt = _round_decimal_paise(
                Decimal(item.qty) * Decimal(effective_unit_price) * billable_hours
            )
            qty_label = f"{item.qty} × {billable_hours.normalize()}h"
        else:
            line_amt = item.qty * effective_unit_price
            qty_label = str(item.qty)
        addons_paise += line_amt
        lines.append(
            PriceLine(
                key=f"addon:{item.addon_id}",
                category="addons",
                label=item.name,
                quantity=qty_label,
                unit=item.unit,
                unit_price_paise=effective_unit_price,
                amount_paise=line_amt,
                taxable=True,
                refundable=False,
            )
        )
    if addons_paise > 0:
        explanations.append(f"Add-ons total: {format_inr(addons_paise)}.")

    # 3. Surcharges (weekend, peak, and PricingRule surcharges)
    surcharges_paise = 0
    if renter_category != RenterCategory.INTERNAL and rental_paise > 0:
        if rate_card.weekend_rule:
            wk_days = [str(d).lower() for d in rate_card.weekend_rule.get("days", ["sat", "sun"])]
            matched_wk_days = [
                d for d in operating_dates if _WEEKDAY_KEYS[d.weekday()] in wk_days
            ]
            if matched_wk_days:
                base_for_wk = rental_paise
                if rate_card.weekend_rule.get("apply_to_addons"):
                    base_for_wk += addons_paise
                full_surcharge, wk_label = _extract_rule_amount(rate_card.weekend_rule, base_for_wk)
                if is_multi_day and len(operating_dates) > 0:
                    wk_amt = _round_decimal_paise(
                        Decimal(full_surcharge) * Decimal(len(matched_wk_days)) / Decimal(len(operating_dates))
                    )
                else:
                    wk_amt = full_surcharge
                if wk_amt > 0:
                    surcharges_paise += wk_amt
                    explanations.append(f"Weekend surcharge ({wk_label}): +{format_inr(wk_amt)}.")
                    lines.append(
                        PriceLine(
                            key="surcharge:weekend",
                            category="surcharge",
                            label=f"Weekend surcharge ({wk_label})",
                            quantity="1",
                            unit="surcharge",
                            unit_price_paise=wk_amt,
                            amount_paise=wk_amt,
                            taxable=True,
                            refundable=False,
                        )
                    )

        if rate_card.peak_rule:
            peak_months = [int(m) for m in rate_card.peak_rule.get("months", [])]
            peak_dates = {str(d) for d in rate_card.peak_rule.get("dates", [])}
            peak_start_hr = rate_card.peak_rule.get("start_hour")
            peak_end_hr = rate_card.peak_rule.get("end_hour")
            month_hit = (not peak_months) or any(d.month in peak_months for d in operating_dates)
            date_hit = (not peak_dates) or any(d.isoformat() in peak_dates for d in operating_dates)
            hour_hit = True
            if peak_start_hr is not None and peak_end_hr is not None:
                hour_hit = start_ist.hour < int(peak_end_hr) and end_ist.hour > int(peak_start_hr)
            if month_hit and date_hit and hour_hit and (peak_months or peak_dates or peak_start_hr is not None):
                base_for_pk = rental_paise
                if rate_card.peak_rule.get("apply_to_addons"):
                    base_for_pk += addons_paise
                pk_amt, pk_label = _extract_rule_amount(rate_card.peak_rule, base_for_pk)
                if pk_amt > 0:
                    surcharges_paise += pk_amt
                    explanations.append(f"Peak period surcharge ({pk_label}): +{format_inr(pk_amt)}.")
                    lines.append(
                        PriceLine(
                            key="surcharge:peak",
                            category="surcharge",
                            label=f"Peak period surcharge ({pk_label})",
                            quantity="1",
                            unit="surcharge",
                            unit_price_paise=pk_amt,
                            amount_paise=pk_amt,
                            taxable=True,
                            refundable=False,
                        )
                    )

        sorted_rules = sorted(pricing_rules, key=lambda r: r.priority)
        for rule in sorted_rules:
            if rule.type != PricingRuleType.SURCHARGE.value:
                continue
            if not _rule_matches(
                rule,
                venue_id=venue.id,
                renter_category=renter_category,
                billable_hours=billable_hours,
                operating_days=len(operating_dates),
                ist_start=start_ist,
                promo_code=promo_code,
            ):
                continue
            amt, lbl = _extract_rule_amount(rule.config, rental_paise)
            if amt > 0:
                surcharges_paise += amt
                explanations.append(f"Surcharge '{rule.name}' ({lbl}): +{format_inr(amt)}.")
                lines.append(
                    PriceLine(
                        key=f"surcharge:{rule.id}",
                        category="surcharge",
                        label=rule.name,
                        quantity="1",
                        unit="surcharge",
                        unit_price_paise=amt,
                        amount_paise=amt,
                        taxable=True,
                        refundable=False,
                    )
                )

    # 4. Cleaning fee
    cleaning_paise = 0 if renter_category == RenterCategory.INTERNAL else max(0, venue.cleaning_fee_paise)
    if renter_category != RenterCategory.INTERNAL:
        for rule in sorted(pricing_rules, key=lambda r: r.priority):
            if rule.type == PricingRuleType.CLEANING.value and _rule_matches(
                rule,
                venue_id=venue.id,
                renter_category=renter_category,
                billable_hours=billable_hours,
                operating_days=len(operating_dates),
                ist_start=start_ist,
                promo_code=promo_code,
            ):
                override_clean = rule.config.get("fixed_paise")
                if override_clean is not None:
                    cleaning_paise = int(override_clean)
    if cleaning_paise > 0:
        explanations.append(f"Cleaning charges: {format_inr(cleaning_paise)}.")
        lines.append(
            PriceLine(
                key="cleaning",
                category="cleaning",
                label="Cleaning & venue preparation charges",
                quantity="1",
                unit="event",
                unit_price_paise=cleaning_paise,
                amount_paise=cleaning_paise,
                taxable=True,
                refundable=False,
            )
        )

    # 5. Discounts (ordered, non-compounding unless configured)
    discounts_paise = 0
    gross_pre_discount = rental_paise + surcharges_paise + addons_paise + cleaning_paise
    if renter_category != RenterCategory.INTERNAL and gross_pre_discount > 0:
        for rule in sorted(pricing_rules, key=lambda r: r.priority):
            if rule.type != PricingRuleType.DISCOUNT.value:
                continue
            if not _rule_matches(
                rule,
                venue_id=venue.id,
                renter_category=renter_category,
                billable_hours=billable_hours,
                operating_days=len(operating_dates),
                ist_start=start_ist,
                promo_code=promo_code,
            ):
                continue
            applies_to = str(rule.config.get("applies_to", "subtotal"))
            base = rental_paise if applies_to == "rental" else gross_pre_discount
            if rule.config.get("compounding"):
                base = max(0, base - discounts_paise)
            disc_amt, disc_lbl = _extract_rule_amount(rule.config, base)
            disc_amt = min(disc_amt, max(0, gross_pre_discount - discounts_paise))
            if disc_amt > 0:
                discounts_paise += disc_amt
                explanations.append(f"Discount '{rule.name}' (-{disc_lbl}): -{format_inr(disc_amt)}.")
                lines.append(
                    PriceLine(
                        key=f"discount:{rule.id}",
                        category="discount",
                        label=rule.name,
                        quantity="1",
                        unit="discount",
                        unit_price_paise=-disc_amt,
                        amount_paise=-disc_amt,
                        taxable=True,
                        refundable=False,
                    )
                )

    raw_subtotal_paise = max(0, gross_pre_discount - discounts_paise)

    # 6. Tax calculation (exclusive vs inclusive, intra-state CGST+SGST vs inter-state IGST)
    effective_state = (customer_state_code or tax_config.state_code).strip()
    split_cgst_sgst = (
        effective_state == tax_config.state_code.strip()
        and tax_config.split_cgst_sgst_when_same_state
    )
    tax_lines_map = {line.key: line for line in tax_config.lines}

    rental_bucket = rental_paise + surcharges_paise
    # Allocate discount starting from rental bucket then addons then cleaning
    rem_disc = discounts_paise
    disc_on_rental = min(rental_bucket, rem_disc)
    rem_disc -= disc_on_rental
    disc_on_addons = min(addons_paise, rem_disc)
    rem_disc -= disc_on_addons
    disc_on_cleaning = min(cleaning_paise, rem_disc)

    category_amounts: list[tuple[str, str, str, int]] = [
        ("rental", "Venue rental", "997212", rental_bucket - disc_on_rental),
        ("addons", "Add-ons and equipment", "997319", addons_paise - disc_on_addons),
        ("cleaning", "Cleaning charges", "998533", cleaning_paise - disc_on_cleaning),
    ]

    tax_breakdown: list[TaxBreakdownLine] = []
    total_tax_paise = 0
    total_cgst_paise = 0
    total_sgst_paise = 0
    total_igst_paise = 0
    exclusive_subtotal_paise = 0

    if not tax_config.gst_enabled or renter_category == RenterCategory.INTERNAL:
        exclusive_subtotal_paise = raw_subtotal_paise
    else:
        for cat_key, def_label, def_sac, cat_amount in category_amounts:
            if cat_amount <= 0:
                continue
            cfg_line = tax_lines_map.get(cat_key)
            rate_pct = cfg_line.rate_percent if cfg_line else 18
            sac = cfg_line.sac if cfg_line else def_sac
            label = cfg_line.label if cfg_line else def_label

            if tax_config.price_entry_mode == TaxPriceEntryMode.INCLUSIVE:
                line_tax = _round_decimal_paise(
                    Decimal(cat_amount) * Decimal(rate_pct) / Decimal(100 + rate_pct)
                )
                taxable_base = cat_amount - line_tax
            else:
                taxable_base = cat_amount
                line_tax = _round_decimal_paise(
                    Decimal(taxable_base) * Decimal(rate_pct) / Decimal(100)
                )

            if split_cgst_sgst:
                cgst = line_tax // 2
                sgst = line_tax - cgst
                igst = 0
            else:
                cgst = 0
                sgst = 0
                igst = line_tax

            exclusive_subtotal_paise += taxable_base
            total_tax_paise += line_tax
            total_cgst_paise += cgst
            total_sgst_paise += sgst
            total_igst_paise += igst

            tax_breakdown.append(
                TaxBreakdownLine(
                    key=cat_key,
                    label=label,
                    sac=sac,
                    rate_percent=rate_pct,
                    taxable_paise=taxable_base,
                    cgst_paise=cgst,
                    sgst_paise=sgst,
                    igst_paise=igst,
                    total_tax_paise=line_tax,
                )
            )

        if total_tax_paise > 0:
            if split_cgst_sgst:
                lines.append(
                    PriceLine(
                        key="tax:cgst",
                        category="tax",
                        label="CGST",
                        quantity="1",
                        unit="tax",
                        unit_price_paise=total_cgst_paise,
                        amount_paise=total_cgst_paise,
                        taxable=False,
                        refundable=False,
                    )
                )
                lines.append(
                    PriceLine(
                        key="tax:sgst",
                        category="tax",
                        label="SGST",
                        quantity="1",
                        unit="tax",
                        unit_price_paise=total_sgst_paise,
                        amount_paise=total_sgst_paise,
                        taxable=False,
                        refundable=False,
                    )
                )
                explanations.append(
                    f"GST (intra-state CGST {format_inr(total_cgst_paise)} + SGST {format_inr(total_sgst_paise)}): {format_inr(total_tax_paise)}."
                )
            else:
                lines.append(
                    PriceLine(
                        key="tax:igst",
                        category="tax",
                        label="IGST",
                        quantity="1",
                        unit="tax",
                        unit_price_paise=total_igst_paise,
                        amount_paise=total_igst_paise,
                        taxable=False,
                        refundable=False,
                    )
                )
                explanations.append(f"GST (inter-state IGST): {format_inr(total_igst_paise)}.")

    # 7. Rounding rule
    pre_round_taxable_total = exclusive_subtotal_paise + total_tax_paise
    if tax_config.rounding == TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL and tax_config.gst_enabled and renter_category != RenterCategory.INTERNAL:
        rounded_taxable_total = round_nearest_rupee_paise(pre_round_taxable_total)
        round_off_paise = rounded_taxable_total - pre_round_taxable_total
    else:
        rounded_taxable_total = pre_round_taxable_total
        round_off_paise = 0

    if round_off_paise != 0:
        lines.append(
            PriceLine(
                key="round_off",
                category="round_off",
                label="Rounding adjustment (nearest rupee)",
                quantity="1",
                unit="round_off",
                unit_price_paise=round_off_paise,
                amount_paise=round_off_paise,
                taxable=False,
                refundable=False,
            )
        )
        explanations.append(f"Total rounded to nearest rupee ({round_off_paise:+d} paise).")

    # 8. Refundable security deposit (untaxed)
    deposit_paise, deposit_desc = _resolve_deposit(
        deposit_policy=deposit_policy,
        venue=venue,
        renter_category=renter_category,
        rental_with_surcharges_paise=rental_paise + surcharges_paise,
        include_deposit=include_deposit,
    )
    if deposit_paise > 0 and deposit_desc is not None:
        lines.append(
            PriceLine(
                key="deposit",
                category="deposit",
                label=deposit_desc,
                quantity="1",
                unit="deposit",
                unit_price_paise=deposit_paise,
                amount_paise=deposit_paise,
                taxable=False,
                refundable=True,
            )
        )
        explanations.append(f"Refundable security deposit (not taxed): {format_inr(deposit_paise)}.")

    total_paise = rounded_taxable_total + deposit_paise

    hash_payload = {
        "venue_id": str(venue.id),
        "renter_category": renter_category.value,
        "starts_at": start_utc.isoformat(),
        "ends_at": end_utc.isoformat(),
        "addons": [
            {"id": str(a.addon_id), "qty": a.qty, "unit_price_paise": a.unit_price_paise}
            for a in sorted(addons, key=lambda x: str(x.addon_id))
        ],
        "subtotal_paise": exclusive_subtotal_paise,
        "tax_paise": total_tax_paise,
        "round_off_paise": round_off_paise,
        "deposit_paise": deposit_paise,
        "total_paise": total_paise,
    }
    quote_hash = hashlib.sha256(
        json.dumps(hash_payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    ).hexdigest()

    return PriceQuote(
        venue_id=venue.id,
        venue_name=venue.name,
        renter_category=renter_category,
        starts_at=start_utc,
        ends_at=end_utc,
        duration_minutes=duration_minutes,
        rate_strategy=rate_strategy,
        lines=lines,
        explanations=explanations,
        rental_paise=rental_paise,
        surcharges_paise=surcharges_paise,
        addons_paise=addons_paise,
        cleaning_paise=cleaning_paise,
        discounts_paise=discounts_paise,
        subtotal_paise=exclusive_subtotal_paise,
        tax_paise=total_tax_paise,
        cgst_paise=total_cgst_paise,
        sgst_paise=total_sgst_paise,
        igst_paise=total_igst_paise,
        round_off_paise=round_off_paise,
        deposit_paise=deposit_paise,
        total_paise=total_paise,
        tax_breakdown=tax_breakdown,
        place_of_supply_state_code=effective_state,
        gst_enabled=tax_config.gst_enabled and renter_category != RenterCategory.INTERNAL,
        price_entry_mode=tax_config.price_entry_mode,
        rounding=tax_config.rounding,
        quote_hash=quote_hash,
        generated_at=generated_at or utc_now(),
    )


def calculate_cancellation_refund(
    *,
    policy: CancellationConfig,
    booking_amount_paise: int,
    hours_before: int,
    initiated_by: str = "renter",
    rental_paise: int | None = None,
    addons_paise: int | None = None,
    cleaning_paise: int | None = None,
) -> CancellationPreviewResponse:
    """Compute exact refund estimate under configurable cancellation tiers."""
    if rental_paise is not None or addons_paise is not None or cleaning_paise is not None:
        eligible = 0
        if "rental" in policy.applies_to and rental_paise is not None:
            eligible += rental_paise
        if "addons" in policy.applies_to and addons_paise is not None:
            eligible += addons_paise
        if "cleaning" in policy.applies_to and cleaning_paise is not None:
            eligible += cleaning_paise
        eligible = min(eligible, booking_amount_paise)
    else:
        eligible = booking_amount_paise

    if initiated_by == "institute_priority":
        refund_pct = policy.institute_priority_refund_percent
        non_ref = 0
        explanation = f"Institute priority override: {refund_pct}% refund of {format_inr(eligible)}."
    elif initiated_by == "staff":
        refund_pct = policy.staff_initiated_refund_percent
        non_ref = 0
        explanation = f"Staff-initiated cancellation: {refund_pct}% refund of {format_inr(eligible)}."
    else:
        sorted_tiers = sorted(policy.tiers, key=lambda t: t.min_hours_before, reverse=True)
        matched_tier = next(
            (t for t in sorted_tiers if hours_before >= t.min_hours_before),
            sorted_tiers[-1],
        )
        refund_pct = matched_tier.refund_percent
        non_ref = min(eligible, policy.non_refundable_fees_paise)
        explanation = (
            f"Cancelled {hours_before} hr(s) before start (>= {matched_tier.min_hours_before} hr tier): "
            f"{refund_pct}% refund."
        )

    base_after_fee = max(0, eligible - non_ref)
    refund_paise = _round_decimal_paise(Decimal(base_after_fee) * Decimal(refund_pct) / Decimal(100))
    retained_paise = max(0, booking_amount_paise - refund_paise)
    return CancellationPreviewResponse(
        booking_amount_paise=booking_amount_paise,
        eligible_amount_paise=eligible,
        hours_before=hours_before,
        initiated_by=initiated_by,
        refund_percent=refund_pct,
        non_refundable_fees_paise=non_ref,
        refund_paise=refund_paise,
        retained_paise=retained_paise,
        explanation=explanation,
    )
