"""Unit tests for GST tax computation, GSTIN checksum, rounding, and credit notes."""

import pytest

from app.core.enums import TaxPriceEntryMode, TaxRoundingMode
from app.modules.invoices.tax import (
    TaxLineInput,
    compute_gst_tax,
    compute_proportional_credit_note_tax,
    validate_gstin,
)
from app.modules.settings.schemas import TaxConfig, TaxLineConfig


def _default_tax_config(**overrides: object) -> TaxConfig:
    base = {
        "gst_enabled": True,
        "gstin": "",
        "legal_name": "SJB Institute of Technology",
        "state_code": "29",
        "state_name": "Karnataka",
        "price_entry_mode": TaxPriceEntryMode.EXCLUSIVE,
        "lines": [
            TaxLineConfig(key="rental", label="Venue rental", sac="997212", rate_percent=18),
            TaxLineConfig(key="addons", label="Add-ons and equipment", sac="997319", rate_percent=18),
            TaxLineConfig(key="cleaning", label="Cleaning charges", sac="998533", rate_percent=18),
        ],
        "deposit_taxable": False,
        "split_cgst_sgst_when_same_state": True,
        "rounding": TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL,
    }
    base.update(overrides)
    return TaxConfig.model_validate(base)


def test_worked_example_main_auditorium_saturday() -> None:
    """Verify exact worked example from product decisions §10."""
    cfg = _default_tax_config()
    lines = [
        TaxLineInput(
            key="rental",
            description="Main Auditorium half-day + 15% Saturday surcharge",
            amount_paise=3_450_000,
        ),
        TaxLineInput(
            key="addons",
            description="25 extra chairs x Rs 25",
            amount_paise=62_500,
            qty=25,
            unit_price_paise=2_500,
        ),
        TaxLineInput(
            key="cleaning",
            description="Cleaning charges",
            amount_paise=200_000,
        ),
    ]
    result = compute_gst_tax(
        tax_config=cfg,
        lines=lines,
        deposit_paise=500_000,
        customer_state_code="29",
    )
    assert result.is_intra_state is True
    assert result.taxable_subtotal_paise == 3_712_500  # Rs 37,125
    assert result.tax_total_paise == 668_250  # Rs 6,682.50
    assert result.cgst_total_paise == 334_125
    assert result.sgst_total_paise == 334_125
    assert result.igst_total_paise == 0
    assert result.pre_round_invoice_total_paise == 4_380_750
    assert result.round_off_paise == 50
    assert result.invoice_total_paise == 4_380_800  # Rs 43,808
    assert result.deposit_paise == 500_000  # Rs 5,000 untaxed
    assert result.grand_total_paise == 4_880_800  # Rs 48,808
    assert result.amount_in_words == "Rupees Forty-Eight Thousand Eight Hundred and Eight Only"
    assert len(result.hsn_summary) == 3


def test_inter_state_igst_via_gstin_and_state_code() -> None:
    cfg = _default_tax_config()
    lines = [TaxLineInput(key="rental", description="Main Auditorium", amount_paise=1_000_000)]

    # Valid Maharashtra GSTIN forces state 27 -> IGST
    res = compute_gst_tax(
        tax_config=cfg,
        lines=lines,
        customer_gstin="27AAPFU0939F1ZV",
    )
    assert res.is_intra_state is False
    assert res.customer_state_code == "27"
    assert res.place_of_supply == "27 - Maharashtra"
    assert res.cgst_total_paise == 0
    assert res.sgst_total_paise == 0
    assert res.igst_total_paise == 180_000
    assert res.invoice_total_paise == 1_180_000


def test_inclusive_price_entry_and_nearest_paise_rounding() -> None:
    cfg = _default_tax_config(
        price_entry_mode=TaxPriceEntryMode.INCLUSIVE,
        rounding=TaxRoundingMode.NEAREST_PAISE,
    )
    lines = [TaxLineInput(key="rental", description="Board Room", amount_paise=118_000)]
    res = compute_gst_tax(tax_config=cfg, lines=lines, customer_state_code="29")
    assert res.taxable_subtotal_paise == 100_000
    assert res.tax_total_paise == 18_000
    assert res.cgst_total_paise == 9_000
    assert res.sgst_total_paise == 9_000
    assert res.round_off_paise == 0
    assert res.invoice_total_paise == 118_000


def test_gst_disabled_and_discount_proration() -> None:
    cfg_no_gst = _default_tax_config(gst_enabled=False)
    res_no_gst = compute_gst_tax(
        tax_config=cfg_no_gst,
        lines=[TaxLineInput(key="rental", description="Hall", amount_paise=500_000)],
        discount_paise=50_000,
        deposit_paise=200_000,
    )
    assert res_no_gst.taxable_subtotal_paise == 450_000
    assert res_no_gst.tax_total_paise == 0
    assert res_no_gst.grand_total_paise == 650_000


def test_gstin_validation_cases() -> None:
    assert validate_gstin(None) is None
    assert validate_gstin("   ") is None
    assert validate_gstin("29aadcb2230m1zp") == "29AADCB2230M1ZP"
    assert validate_gstin("27AAPFU0939F1ZV") == "27AAPFU0939F1ZV"

    with pytest.raises(ValueError, match="checksum"):
        validate_gstin("29AADCB2230M1ZA")

    with pytest.raises(ValueError, match="state code"):
        validate_gstin("88AADCB2230M1ZP")

    with pytest.raises(ValueError, match="format"):
        validate_gstin("BADGSTIN123")


def test_proportional_credit_note_tax() -> None:
    orig_totals = {
        "taxable_subtotal_paise": 1_000_000,
        "cgst_total_paise": 90_000,
        "sgst_total_paise": 90_000,
        "igst_total_paise": 0,
        "invoice_total_paise": 1_180_000,
        "grand_total_paise": 1_680_000,
    }
    half = compute_proportional_credit_note_tax(
        original_totals=orig_totals, refund_amount_paise=590_000
    )
    assert half["taxable_subtotal_paise"] == 500_000
    assert half["cgst_total_paise"] == 45_000
    assert half["sgst_total_paise"] == 45_000
    assert half["grand_total_paise"] == 590_000
