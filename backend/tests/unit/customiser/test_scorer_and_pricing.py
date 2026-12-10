"""Tests for hard filters, deterministic scoring monotonicity, worked-example pricing, and prefill."""

from datetime import UTC, datetime, timedelta

from app.core.database import new_uuid7
from app.core.enums import BookingMode, BookingStatus, RenterCategory, VenueStatus
from app.core.models.venues import Addon, Facility, RateCard, Venue, VenueAddon
from app.modules.customiser.pricing_helper import AddonQuoteInput, estimate_venue_price
from app.modules.customiser.scorer import (
    DEFAULT_WEIGHTS,
    VenueCandidateData,
    compute_budget_fit,
    compute_capacity_fit,
    score_candidates,
)

NOW_UTC = datetime(2026, 12, 10, 6, 0, tzinfo=UTC)
SAT_START = datetime(2026, 12, 19, 3, 30, tzinfo=UTC)  # Sat 09:00 IST
SAT_END = SAT_START + timedelta(hours=6)  # Sat 15:00 IST (6 hours)


def _make_venue(name: str, capacity: int, *, tags: list[str] | None = None, cleaning: int = 200_000) -> Venue:
    return Venue(
        id=new_uuid7(),
        slug=name.lower().replace(" ", "-"),
        name=name,
        category="auditorium" if capacity >= 500 else "seminar_hall",
        description="Campus venue",
        capacity=capacity,
        location_text="SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        buffer_minutes=30,
        min_lead_hours=24,
        max_advance_days=30,
        hours={"mon": {"open": "08:00", "close": "20:00", "closed": False}, "sat": {"open": "08:00", "close": "20:00", "closed": False}},
        tags=tags or [],
        cleaning_fee_paise=cleaning,
        sort_order=1,
    )


def test_worked_example_pricing_matches_product_rule_10() -> None:
    """Verify File 01 §10 worked example: Main Auditorium, ext org, 6h Saturday."""
    venue = _make_venue("Main Auditorium", 1000, cleaning=200_000)
    rc = RateCard(
        id=new_uuid7(),
        venue_id=venue.id,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
        hourly_paise=None,
        half_day_paise=3_000_000,
        full_day_paise=5_000_000,
        half_day_hours=6,
        full_day_hours=10,
        weekend_rule={"percent": 15},
    )
    chairs = Addon(
        id=new_uuid7(),
        slug="extra-chairs",
        name="Extra Chairs",
        unit="piece",
        price_paise=2_500,
        min_qty=1,
        max_qty=200,
    )
    estimate = estimate_venue_price(
        venue=venue,
        rate_card=rc,
        duration_hours=6,
        renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=SAT_START,
        addons=[AddonQuoteInput(addon=chairs, venue_addon=None, qty=25)],
        pricing_rules=[],
        tax_config={
            "gst_enabled": True,
            "price_entry_mode": "exclusive",
            "rounding": "nearest_rupee_on_total",
            "lines": [
                {"key": "rental", "label": "Venue rental", "sac": "997212", "rate_percent": 18},
                {"key": "addons", "label": "Add-ons", "sac": "997319", "rate_percent": 18},
                {"key": "cleaning", "label": "Cleaning", "sac": "998533", "rate_percent": 18},
            ],
        },
        deposit_policy={"enabled": True, "mode": "fixed", "fixed_paise": 500_000},
    )
    assert estimate.rental_paise == 3_000_000
    assert estimate.surcharge_paise == 450_000
    assert estimate.addons_paise == 62_500
    assert estimate.cleaning_paise == 200_000
    assert estimate.subtotal_paise == 3_712_500  # Rs 37,125
    assert estimate.tax_paise == 668_300  # Rs 6,682.50 rounded to nearest rupee on total -> Rs 43,808 total
    assert estimate.estimated_cost_paise == 4_380_800
    assert estimate.deposit_paise == 500_000
    assert estimate.total_payable_paise == 4_880_800


def test_scoring_monotonicity_properties() -> None:
    # Capacity fit peaks in [1.0, 1.4]x, strictly exceeds tight (<1.0) and oversized (>1.4)
    assert compute_capacity_fit(450, 400) == 1.0
    assert compute_capacity_fit(380, 400) < compute_capacity_fit(400, 400)
    assert compute_capacity_fit(370, 400) < compute_capacity_fit(390, 400)
    assert compute_capacity_fit(1200, 400) < compute_capacity_fit(700, 400) < 1.0

    # Budget fit strictly decreases as cost rises
    assert compute_budget_fit(2_000_000, 4_000_000) > compute_budget_fit(3_500_000, 4_000_000)
    assert compute_budget_fit(4_000_000, 4_000_000) > compute_budget_fit(4_400_000, 4_000_000)
    assert compute_budget_fit(4_700_000, 4_000_000) == 0.0


def test_hard_filters_flags_and_prefill_contract() -> None:
    v_best = _make_venue("Main Auditorium", 500, tags=["stage", "ac", "parking"], cleaning=100_000)
    v_tight = _make_venue("Tight Hall", 370, tags=["stage", "ac"], cleaning=50_000)
    v_too_small = _make_venue("Tiny Room", 50, tags=["stage"])
    v_no_stage = _make_venue("Open Lawn", 600, tags=["parking"])
    v_busy = _make_venue("Busy Auditorium", 500, tags=["stage", "ac"])
    v_over_budget_cap = _make_venue("Expensive Hall", 500, tags=["stage", "ac"])

    mic_fac = Facility(id=new_uuid7(), slug="microphone", name="Microphone", icon="mic")
    proj_fac = Facility(id=new_uuid7(), slug="projector", name="Projector", icon="projector")
    mic_addon = Addon(
        id=new_uuid7(),
        slug="wireless-mic",
        name="Wireless Microphone",
        unit="piece",
        price_paise=50_000,
        min_qty=1,
        max_qty=10,
    )

    def _cand(v: Venue, half_day_paise: int, *, is_free: bool = True, facs: list[Facility] | None = None) -> VenueCandidateData:
        rc = RateCard(
            id=new_uuid7(),
            venue_id=v.id,
            renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
            half_day_paise=half_day_paise,
            full_day_paise=half_day_paise * 2,
            half_day_hours=6,
            full_day_hours=10,
        )
        return VenueCandidateData(
            venue=v,
            cover_media=None,
            facilities=facs if facs is not None else [mic_fac, proj_fac],
            addons=[(mic_addon, VenueAddon(venue_id=v.id, addon_id=mic_addon.id))],
            rate_cards=[rc],
            is_free=is_free,
            nearest_alt_start=SAT_START + timedelta(days=1) if not is_free else None,
            nearest_alt_end=SAT_END + timedelta(days=1) if not is_free else None,
        )

    candidates = [
        _cand(v_best, 2_500_000),  # (2.5M + 100k + 100k) * 1.18 = 3,186,000 <= 4M budget
        _cand(v_tight, 2_500_000),  # 370 seats for 400 guests -> tight_capacity flag
        _cand(v_too_small, 1_000_000),  # < 360 -> hard-filtered out
        _cand(v_no_stage, 2_000_000),  # missing stage -> hard-filtered out
        _cand(v_busy, 2_000_000, is_free=False),  # unavailable -> hard-filtered out
        _cand(v_over_budget_cap, 5_000_000),  # > 1.15 * 4M -> hard-filtered out
    ]

    results, alt_note = score_candidates(
        candidates,
        answers={
            "occupancy": 400,
            "event_type": "conference",
            "stage": True,
            "facilities": ["microphone", "projector"],
            "budget_paise": 4_000_000,
            "duration_hours": 6,
            "date_window": {"starts_at": SAT_START.isoformat(), "ends_at": SAT_END.isoformat()},
        },
        weights=DEFAULT_WEIGHTS,
        pricing_rules=[],
        tax_config={"gst_enabled": True, "price_entry_mode": "exclusive", "rounding": "nearest_rupee_on_total", "lines": []},
        deposit_policy={"enabled": True, "mode": "fixed", "fixed_paise": 500_000},
        default_hours={},
        now_utc=NOW_UTC,
        allow_alternatives=False,
    )

    assert alt_note is None
    returned_names = [r.venue.name for r in results]
    assert returned_names == ["Main Auditorium", "Tight Hall"]
    assert results[0].label == "Best match"
    assert results[0].is_tight is False
    assert results[0].prefill.venue_id == v_best.id
    assert results[0].prefill.attendees == 400
    assert results[0].prefill.layout == "theatre"
    assert len(results[0].prefill.addons) == 1
    assert results[1].is_tight is True
    assert "tight_capacity" in results[1].flags

    # Also verify over-budget within 15% tolerance is kept and flagged
    v_border = _make_venue("Borderline Hall", 450, tags=["stage"])
    border_results, _ = score_candidates(
        [_cand(v_border, 3_750_000)],  # (3.75M + 200k) * 1.18 = 4,661,000 > 4,600,000
        answers={"occupancy": 400, "budget_paise": 4_000_000, "duration_hours": 6},
        weights=DEFAULT_WEIGHTS,
        pricing_rules=[],
        tax_config={"gst_enabled": True, "price_entry_mode": "exclusive", "rounding": "nearest_rupee_on_total", "lines": []},
        deposit_policy={"enabled": False},
        default_hours={},
        now_utc=NOW_UTC,
    )
    assert border_results == []  # 4,661,000 > 4,600,000 (115% of 4M)

    border_results_ok, _ = score_candidates(
        [_cand(v_border, 3_400_000)],  # (3.4M + 200k + 100k)*1.18 = 4,366,000 (between 4.0M and 4.6M)
        answers={"occupancy": 400, "budget_paise": 4_000_000, "duration_hours": 6},
        weights=DEFAULT_WEIGHTS,
        pricing_rules=[],
        tax_config={"gst_enabled": True, "price_entry_mode": "exclusive", "rounding": "nearest_rupee_on_total", "lines": []},
        deposit_policy={"enabled": False},
        default_hours={},
        now_utc=NOW_UTC,
    )
    assert len(border_results_ok) == 1
    assert border_results_ok[0].is_over_budget is True
    assert "over_budget" in border_results_ok[0].flags


def test_pricing_helper_variants_peak_inclusive_and_percent_deposit() -> None:
    from app.core.enums import AddonUnit, PricingRuleScope, PricingRuleType
    from app.core.models.venues import PricingRule, VenueAddon

    venue = _make_venue("Seminar Hall", 120, cleaning=100_000)
    rc = RateCard(
        id=new_uuid7(),
        venue_id=venue.id,
        renter_category=RenterCategory.EXTERNAL_INDIVIDUAL.value,
        hourly_paise=200_000,
        half_day_paise=700_000,
        full_day_paise=1_200_000,
        half_day_hours=4,
        full_day_hours=8,
        peak_rule={"type": "percent", "value": 10, "months": [12], "start_hour": 8, "end_hour": 18},
        is_active=True,
    )
    hourly_addon = Addon(
        id=new_uuid7(),
        slug="stream-crew",
        name="Streaming Crew",
        unit=AddonUnit.HOUR.value,
        price_paise=100_000,
        is_active=True,
    )
    va = VenueAddon(venue_id=venue.id, addon_id=hourly_addon.id, price_override_paise=80_000)
    disc_rule = PricingRule(
        id=new_uuid7(),
        name="Early Discount",
        scope=PricingRuleScope.GLOBAL.value,
        type=PricingRuleType.DISCOUNT.value,
        config={"percent": 10},
        priority=10,
        is_active=True,
    )
    sur_rule = PricingRule(
        id=new_uuid7(),
        name="Evening Fee",
        scope=PricingRuleScope.VENUE.value,
        venue_id=venue.id,
        type=PricingRuleType.SURCHARGE.value,
        config={"flat_paise": 50_000},
        priority=20,
        is_active=True,
    )

    est = estimate_venue_price(
        venue=venue,
        rate_card=rc,
        duration_hours=10,  # 1 full day (1.2M) + 2h hourly (400k) = 1.6M
        renter_category=RenterCategory.EXTERNAL_INDIVIDUAL.value,
        starts_at=SAT_START,  # Dec 19, 09:00 IST -> matches peak rule
        addons=[AddonQuoteInput(addon=hourly_addon, venue_addon=va, qty=1)],
        pricing_rules=[disc_rule, sur_rule],
        tax_config={"gst_enabled": True, "price_entry_mode": "inclusive", "lines": []},
        deposit_policy={
            "enabled": True,
            "mode": "percent_of_rental",
            "percent": 10,
            "min_paise": 200_000,
            "max_paise": 2_500_000,
        },
    )
    assert est.rental_paise == 1_600_000
    assert est.addons_paise == 800_000  # 1 * 10h * 80,000
    assert est.discount_paise == 160_000
    assert est.deposit_paise == 200_000  # clamped to min_paise

    est_internal = estimate_venue_price(
        venue=venue,
        rate_card=rc,
        duration_hours=2,
        renter_category=RenterCategory.INTERNAL.value,
        starts_at=SAT_START,
        addons=[],
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": True, "mode": "fixed", "fixed_paise": 500_000},
    )
    assert est_internal.deposit_paise == 0


_ = BookingStatus.CONFIRMED
