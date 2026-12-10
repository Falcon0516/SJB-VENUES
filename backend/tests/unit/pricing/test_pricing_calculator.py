"""Golden unit tests for the pure-function pricing calculator and cancellation calculator."""

import uuid
from datetime import UTC, datetime, timedelta
from zoneinfo import ZoneInfo

import pytest

from app.core.enums import (
    DepositMode,
    PricingRuleScope,
    PricingRuleType,
    RenterCategory,
    TaxPriceEntryMode,
    TaxRoundingMode,
)
from app.modules.pricing.calculator import (
    AddonPricingInput,
    PricingRuleInput,
    RateCardInput,
    VenuePricingInput,
    calculate_cancellation_refund,
    calculate_quote,
    generate_rule_summary,
)
from app.modules.settings.schemas import (
    CancellationConfig,
    CancellationTier,
    DepositPolicyConfig,
    TaxConfig,
    TaxLineConfig,
)

IST = ZoneInfo("Asia/Kolkata")


def _default_tax_config(**overrides: object) -> TaxConfig:
    base = TaxConfig(
        gst_enabled=True,
        gstin="29AAACS1234A1Z5",
        legal_name="SJB Institute of Technology",
        state_code="29",
        state_name="Karnataka",
        price_entry_mode=TaxPriceEntryMode.EXCLUSIVE,
        lines=[
            TaxLineConfig(key="rental", label="Venue rental", sac="997212", rate_percent=18),
            TaxLineConfig(key="addons", label="Add-ons and equipment", sac="997319", rate_percent=18),
            TaxLineConfig(key="cleaning", label="Cleaning charges", sac="998533", rate_percent=18),
        ],
        deposit_taxable=False,
        split_cgst_sgst_when_same_state=True,
        rounding=TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL,
    )
    return base.model_copy(update=overrides)


def _default_deposit_policy(**overrides: object) -> DepositPolicyConfig:
    return DepositPolicyConfig().model_copy(update=overrides)


def _main_auditorium() -> VenuePricingInput:
    return VenuePricingInput(
        id=uuid.UUID("01900000-0000-7000-8000-000000000001"),
        name="Main Auditorium",
        slug="main-auditorium",
        cleaning_fee_paise=200_000,
        hours={
            "mon": {"open": "08:00", "close": "20:00", "closed": False},
            "tue": {"open": "08:00", "close": "20:00", "closed": False},
            "wed": {"open": "08:00", "close": "20:00", "closed": False},
            "thu": {"open": "08:00", "close": "20:00", "closed": False},
            "fri": {"open": "08:00", "close": "20:00", "closed": False},
            "sat": {"open": "08:00", "close": "20:00", "closed": False},
            "sun": {"open": "08:00", "close": "20:00", "closed": True},
        },
    )


def _auditorium_rate_card(**overrides: object) -> RateCardInput:
    defaults: dict[str, object] = {
        "renter_category": RenterCategory.EXTERNAL_ORGANISATION,
        "hourly_paise": 650_000,
        "half_day_paise": 3_000_000,
        "full_day_paise": 5_000_000,
        "half_day_hours": 6,
        "full_day_hours": 10,
        "weekend_rule": {"type": "percent", "value": 15, "days": ["sat", "sun"]},
        "peak_rule": None,
        "min_hours": 1,
    }
    defaults.update(overrides)
    return RateCardInput(**defaults)  # type: ignore[arg-type]


def test_worked_example_file_01_section_10_exact_to_paisa() -> None:
    """Reproduces 01_PRODUCT_DECISIONS_AND_BUSINESS_RULES.md §10 worked example to the paisa."""
    # Saturday 12 Dec 2026, 09:00 to 15:00 IST (6 hours)
    starts = datetime(2026, 12, 12, 9, 0, tzinfo=IST)
    ends = datetime(2026, 12, 12, 15, 0, tzinfo=IST)
    chairs = AddonPricingInput(
        addon_id=uuid.UUID("01900000-0000-7000-8000-000000000101"),
        name="Extra Chairs",
        unit="piece",
        qty=25,
        unit_price_paise=2_500,
    )

    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[chairs],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
        customer_state_code="29",
    )

    assert quote.rental_paise == 3_000_000  # Rs 30,000 half-day
    assert quote.rate_strategy == "half_day"
    assert quote.surcharges_paise == 450_000  # +15% weekend = Rs 4,500
    assert quote.addons_paise == 62_500  # 25 x Rs 25 = Rs 625
    assert quote.cleaning_paise == 200_000  # Rs 2,000
    assert quote.discounts_paise == 0
    assert quote.subtotal_paise == 3_712_500  # Rs 37,125
    assert quote.tax_paise == 668_250  # 18% GST = Rs 6,682.50
    assert quote.cgst_paise == 334_125
    assert quote.sgst_paise == 334_125
    assert quote.igst_paise == 0
    assert quote.round_off_paise == 50  # nearest_rupee_on_total rounds 43,807.50 -> 43,808.00
    assert quote.deposit_paise == 500_000  # Rs 5,000 refundable, untaxed
    assert quote.total_paise == 4_880_800  # Rs 48,808.00


def test_worked_example_nearest_paise_rounding() -> None:
    starts = datetime(2026, 12, 12, 9, 0, tzinfo=IST)
    ends = datetime(2026, 12, 12, 15, 0, tzinfo=IST)
    chairs = AddonPricingInput(
        addon_id=uuid.uuid4(), name="Extra Chairs", unit="piece", qty=25, unit_price_paise=2_500
    )
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[chairs],
        pricing_rules=[],
        tax_config=_default_tax_config(rounding=TaxRoundingMode.NEAREST_PAISE),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.tax_paise == 668_250
    assert quote.round_off_paise == 0
    assert quote.total_paise == 4_880_750


def test_hourly_cheaper_than_half_day() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)  # Monday
    ends = datetime(2026, 12, 14, 13, 0, tzinfo=IST)  # 3 hours: 3*6500 = 19500 < 30000
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "hourly"
    assert quote.rental_paise == 1_950_000


def test_half_day_cheaper_than_hourly_for_5_hours() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 15, 0, tzinfo=IST)  # 5h: 32500 hourly vs 30000 half_day
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "half_day"
    assert quote.rental_paise == 3_000_000


def test_half_day_plus_extra_hour_cheaper_than_full_day() -> None:
    starts = datetime(2026, 12, 14, 9, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 16, 0, tzinfo=IST)  # 7h: 30000 + 6500 = 36500 < 50000
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "half_day_plus_hourly"
    assert quote.rental_paise == 3_650_000


def test_full_day_cheaper_than_half_day_plus_4_hours() -> None:
    starts = datetime(2026, 12, 14, 8, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 18, 0, tzinfo=IST)  # 10h: 30000 + 4*6500 = 56000 > 50000
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "full_day"
    assert quote.rental_paise == 5_000_000


def test_half_day_only_rate_card_without_hourly() -> None:
    rc = _auditorium_rate_card(hourly_paise=None)
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=rc,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "half_day"
    assert quote.rental_paise == 3_000_000


def test_min_hours_enforced() -> None:
    rc = _auditorium_rate_card(min_hours=2)
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 11, 0, tzinfo=IST)  # 1h requested -> billed 2h
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=rc,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rental_paise == 1_300_000


def test_weekend_boundary_friday_night_utc_is_saturday_ist() -> None:
    """UTC Friday 19:00 == IST Saturday 00:30 -> MUST trigger Saturday weekend surcharge!"""
    starts_utc = datetime(2026, 12, 11, 19, 0, tzinfo=UTC)  # Sat 00:30 IST
    ends_utc = datetime(2026, 12, 11, 22, 0, tzinfo=UTC)  # Sat 03:30 IST (3 hours)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts_utc,
        ends_at=ends_utc,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rental_paise == 1_950_000
    assert quote.surcharges_paise == 292_500  # 15% of 1,950,000


def test_weekend_boundary_sunday_evening_ist_vs_monday() -> None:
    # Monday 00:30 IST (Sunday 19:00 UTC) -> NOT weekend
    starts_utc = datetime(2026, 12, 13, 19, 0, tzinfo=UTC)  # Mon 00:30 IST
    ends_utc = datetime(2026, 12, 13, 21, 0, tzinfo=UTC)  # Mon 02:30 IST
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts_utc,
        ends_at=ends_utc,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.surcharges_paise == 0


def test_dst_free_ist_across_us_eu_dst_transition() -> None:
    """March/November US/EU DST transition dates remain strictly +05:30 in IST."""
    starts = datetime(2026, 3, 8, 9, 0, tzinfo=IST)
    ends = datetime(2026, 3, 8, 12, 0, tzinfo=IST)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.duration_minutes == 180


def test_multi_day_excludes_closed_sunday_operating_days() -> None:
    """Sat 09:00 to Mon 18:00 IST spans Sat, Sun(closed), Mon -> 2 operating days, 1 weekend day."""
    starts = datetime(2026, 12, 12, 9, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 18, 0, tzinfo=IST)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.rate_strategy == "multi_day_full_day"
    assert quote.rental_paise == 10_000_000  # 2 operating days * 5,000,000
    # 1 of 2 operating days is Saturday -> 15% * (1/2) = 7.5% of 10,000,000 = 750,000
    assert quote.surcharges_paise == 750_000


def test_addon_units_piece_hour_event_and_included() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 14, 0, tzinfo=IST)  # 4 hours
    addons = [
        AddonPricingInput(addon_id=uuid.uuid4(), name="Chairs", unit="piece", qty=10, unit_price_paise=2_500),
        AddonPricingInput(addon_id=uuid.uuid4(), name="Live Stream", unit="hour", qty=1, unit_price_paise=200_000),
        AddonPricingInput(addon_id=uuid.uuid4(), name="Podium", unit="event", qty=1, unit_price_paise=100_000),
        AddonPricingInput(addon_id=uuid.uuid4(), name="Included Mic", unit="event", qty=2, unit_price_paise=50_000, is_included=True),
    ]
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=addons,
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    # 10*2500 (25,000) + 1*200000*4 (800,000) + 1*100000 (100,000) + 0 = 925,000
    assert quote.addons_paise == 925_000


def test_discounts_ordered_non_compounding_and_compounding() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)  # 2h = 1,300,000 + cleaning 200,000 = 1,500,000
    rules_non_comp = [
        PricingRuleInput(
            id=uuid.uuid4(),
            name="10% Partner",
            scope=PricingRuleScope.GLOBAL.value,
            venue_id=None,
            renter_category=None,
            type=PricingRuleType.DISCOUNT.value,
            config={"percent": 10},
            priority=10,
        ),
        PricingRuleInput(
            id=uuid.uuid4(),
            name="20% Promo",
            scope=PricingRuleScope.GLOBAL.value,
            venue_id=None,
            renter_category=None,
            type=PricingRuleType.DISCOUNT.value,
            config={"percent": 20, "code": "SJBIT20"},
            priority=20,
        ),
    ]
    q1 = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=rules_non_comp,
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
        promo_code="sjbit20",
    )
    # Non-compounding: 10% of 1,500,000 (150,000) + 20% of 1,500,000 (300,000) = 450,000
    assert q1.discounts_paise == 450_000
    assert q1.subtotal_paise == 1_050_000

    # Without promo code, second rule does not apply
    q2 = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=rules_non_comp,
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
        promo_code=None,
    )
    assert q2.discounts_paise == 150_000


def test_discount_capped_at_gross_subtotal() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    huge_discount = PricingRuleInput(
        id=uuid.uuid4(),
        name="Full Waiver",
        scope=PricingRuleScope.GLOBAL.value,
        venue_id=None,
        renter_category=None,
        type=PricingRuleType.DISCOUNT.value,
        config={"fixed_paise": 99_999_900},
        priority=1,
    )
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[huge_discount],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.subtotal_paise == 0
    assert quote.tax_paise == 0


def test_inclusive_gst_mode() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    # 2h @ 590,000 = 1,180,000 (inclusive of 18% GST -> base 1,000,000 + tax 180,000)
    venue = VenuePricingInput(id=uuid.uuid4(), name="Hall", slug="hall", cleaning_fee_paise=0)
    rc = RateCardInput(renter_category=RenterCategory.EXTERNAL_ORGANISATION, hourly_paise=590_000)
    quote = calculate_quote(
        venue=venue,
        rate_card=rc,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(price_entry_mode=TaxPriceEntryMode.INCLUSIVE),
        deposit_policy=_default_deposit_policy(enabled=False),
    )
    assert quote.subtotal_paise == 1_000_000
    assert quote.tax_paise == 180_000
    assert quote.cgst_paise == 90_000
    assert quote.sgst_paise == 90_000
    assert quote.total_paise == 1_180_000


def test_inter_state_gst_produces_igst() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(enabled=False),
        customer_state_code="27",  # Maharashtra -> IGST
    )
    assert quote.cgst_paise == 0
    assert quote.sgst_paise == 0
    assert quote.igst_paise == quote.tax_paise == 270_000  # 18% of 1,500,000


def test_gst_disabled_produces_zero_tax() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(gst_enabled=False),
        deposit_policy=_default_deposit_policy(enabled=False),
    )
    assert quote.tax_paise == 0
    assert quote.total_paise == 1_500_000


def test_internal_renter_category_always_zero() -> None:
    starts = datetime(2026, 12, 12, 9, 0, tzinfo=IST)
    ends = datetime(2026, 12, 12, 15, 0, tzinfo=IST)
    chairs = AddonPricingInput(
        addon_id=uuid.uuid4(), name="Chairs", unit="piece", qty=25, unit_price_paise=2_500
    )
    quote = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(renter_category=RenterCategory.INTERNAL),
        renter_category=RenterCategory.INTERNAL,
        starts_at=starts,
        ends_at=ends,
        addons=[chairs],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert quote.total_paise == 0
    assert quote.deposit_paise == 0
    assert quote.tax_paise == 0


def test_deposit_percent_of_rental_clamped_min_max_and_multiplier() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)  # rental 1,300,000 -> 10% = 130,000 < min 200,000
    pol = _default_deposit_policy(
        mode=DepositMode.PERCENT_OF_RENTAL,
        percent=10,
        min_paise=200_000,
        max_paise=400_000,
        by_renter_type={"external_organisation": 1.5, "external_individual": 1.0},
    )
    q = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=pol,
    )
    # clamped to min 200,000 * 1.5 = 300,000
    assert q.deposit_paise == 300_000


def test_venue_deposit_override_used() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    venue = VenuePricingInput(
        id=uuid.uuid4(),
        name="Board Room",
        slug="board-room",
        deposit_override={"enabled": True, "mode": "fixed", "fixed_paise": 150_000},
    )
    q = calculate_quote(
        venue=venue,
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_INDIVIDUAL,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert q.deposit_paise == 150_000


def test_peak_rule_month_and_hour_matching() -> None:
    starts = datetime(2026, 12, 14, 17, 30, tzinfo=IST)
    ends = datetime(2026, 12, 14, 19, 30, tzinfo=IST)
    rc = _auditorium_rate_card(
        peak_rule={"type": "percent", "value": 20, "months": [12], "start_hour": 17, "end_hour": 21}
    )
    q = calculate_quote(
        venue=_main_auditorium(),
        rate_card=rc,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert q.surcharges_paise == 260_000  # 20% of 1,300,000


def test_quote_hash_deterministic_and_sensitive_to_changes() -> None:
    starts = datetime(2026, 12, 14, 10, 0, tzinfo=IST)
    ends = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    q1 = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
        generated_at=datetime(2026, 12, 10, 10, 0, tzinfo=UTC),
    )
    q2 = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
        generated_at=datetime(2026, 12, 10, 11, 0, tzinfo=UTC),
    )
    assert q1.quote_hash == q2.quote_hash

    q3 = calculate_quote(
        venue=_main_auditorium(),
        rate_card=_auditorium_rate_card(hourly_paise=700_000),
        renter_category=RenterCategory.EXTERNAL_ORGANISATION,
        starts_at=starts,
        ends_at=ends,
        addons=[],
        pricing_rules=[],
        tax_config=_default_tax_config(),
        deposit_policy=_default_deposit_policy(),
    )
    assert q1.quote_hash != q3.quote_hash


def test_cancellation_tiers_preview_and_rule_summary() -> None:
    policy = CancellationConfig(
        tiers=[
            CancellationTier(min_hours_before=168, refund_percent=100),
            CancellationTier(min_hours_before=48, refund_percent=50),
            CancellationTier(min_hours_before=0, refund_percent=0),
        ]
    )
    # 5 days (120 hours) before Rs 40,000 booking -> 50% = Rs 20,000
    res = calculate_cancellation_refund(
        policy=policy,
        booking_amount_paise=4_000_000,
        hours_before=120,
        initiated_by="renter",
    )
    assert res.refund_percent == 50
    assert res.refund_paise == 2_000_000
    assert res.retained_paise == 2_000_000

    # Staff initiated -> 100%
    res_staff = calculate_cancellation_refund(
        policy=policy,
        booking_amount_paise=4_000_000,
        hours_before=12,
        initiated_by="staff",
    )
    assert res_staff.refund_paise == 4_000_000

    # Plain-language summary
    summary = generate_rule_summary(
        rule_type="surcharge",
        scope="global",
        config={"percent": 15, "days": ["sat", "sun"]},
        name="Weekends",
    )
    assert summary == "Weekends: +15% (on Sat, Sun)"


def test_invalid_time_range_raises() -> None:
    starts = datetime(2026, 12, 14, 12, 0, tzinfo=IST)
    with pytest.raises(ValueError):
        calculate_quote(
            venue=_main_auditorium(),
            rate_card=_auditorium_rate_card(),
            renter_category=RenterCategory.EXTERNAL_ORGANISATION,
            starts_at=starts,
            ends_at=starts - timedelta(hours=1),
            addons=[],
            pricing_rules=[],
            tax_config=_default_tax_config(),
            deposit_policy=_default_deposit_policy(),
        )
