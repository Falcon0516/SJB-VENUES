"""Pure GST tax computation, GSTIN validation, and Indian rupee rounding engine."""

import re
from collections import defaultdict
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from pydantic import BaseModel, Field

from app.core.enums import TaxPriceEntryMode, TaxRoundingMode
from app.core.money import amount_in_words_inr, round_nearest_rupee_paise
from app.modules.settings.schemas import TaxConfig, TaxLineConfig

GSTIN_REGEX = re.compile(r"^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$")
_GSTIN_ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

INDIAN_STATE_CODES: dict[str, str] = {
    "01": "Jammu and Kashmir",
    "02": "Himachal Pradesh",
    "03": "Punjab",
    "04": "Chandigarh",
    "05": "Uttarakhand",
    "06": "Haryana",
    "07": "Delhi",
    "08": "Rajasthan",
    "09": "Uttar Pradesh",
    "10": "Bihar",
    "11": "Sikkim",
    "12": "Arunachal Pradesh",
    "13": "Nagaland",
    "14": "Manipur",
    "15": "Mizoram",
    "16": "Tripura",
    "17": "Meghalaya",
    "18": "Assam",
    "19": "West Bengal",
    "20": "Jharkhand",
    "21": "Odisha",
    "22": "Chhattisgarh",
    "23": "Madhya Pradesh",
    "24": "Gujarat",
    "26": "Dadra and Nagar Haveli and Daman and Diu",
    "27": "Maharashtra",
    "29": "Karnataka",
    "30": "Goa",
    "31": "Lakshadweep",
    "32": "Kerala",
    "33": "Tamil Nadu",
    "34": "Puducherry",
    "35": "Andaman and Nicobar Islands",
    "36": "Telangana",
    "37": "Andhra Pradesh",
    "38": "Ladakh",
    "97": "Other Territory",
    "99": "Centre Jurisdiction",
}


def compute_gstin_check_char(prefix_14: str) -> str:
    """Compute the 15th GSTIN checksum character using the mod-36 GSTN algorithm."""
    if len(prefix_14) != 14:
        raise ValueError("GSTIN prefix must be exactly 14 characters.")
    total = 0
    for idx, ch in enumerate(prefix_14):
        val = _GSTIN_ALPHABET.find(ch)
        if val < 0:
            raise ValueError(f"Invalid character '{ch}' in GSTIN.")
        factor = 1 if idx % 2 == 0 else 2
        prod = val * factor
        total += (prod // 36) + (prod % 36)
    check_idx = (36 - (total % 36)) % 36
    return _GSTIN_ALPHABET[check_idx]


def validate_gstin(gstin: str | None) -> str | None:
    """Validate optional 15-character Indian GSTIN format, state code, and checksum."""
    if gstin is None:
        return None
    cleaned = gstin.strip().upper()
    if not cleaned:
        return None
    if not GSTIN_REGEX.match(cleaned):
        raise ValueError("GSTIN must match the 15-character Indian GSTIN format.")
    state_code = cleaned[:2]
    if state_code not in INDIAN_STATE_CODES:
        raise ValueError(f"Invalid GSTIN state code '{state_code}'.")
    expected = compute_gstin_check_char(cleaned[:14])
    if cleaned[14] != expected:
        raise ValueError("GSTIN checksum verification failed.")
    return cleaned


def _round_half_up_decimal(value: Decimal) -> int:
    return int(value.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def _resolve_state_code(
    state_code: str | None,
    state_name: str | None,
    gstin: str | None,
    default_code: str,
    default_name: str,
) -> tuple[str, str]:
    if gstin:
        cleaned = gstin.strip().upper()
        if len(cleaned) >= 2 and cleaned[:2] in INDIAN_STATE_CODES:
            code = cleaned[:2]
            return code, INDIAN_STATE_CODES[code]

    if state_code and state_code.strip():
        code = state_code.strip().zfill(2)
        name = (state_name or "").strip() or INDIAN_STATE_CODES.get(code, default_name)
        return code, name

    if state_name and state_name.strip():
        target = state_name.strip().lower()
        for code, canonical_name in INDIAN_STATE_CODES.items():
            if canonical_name.lower() == target:
                return code, canonical_name

    return default_code.strip().zfill(2), default_name


class TaxLineInput(BaseModel):
    key: str = Field(min_length=1, max_length=64)
    description: str = Field(min_length=1, max_length=255)
    amount_paise: int = Field(ge=0)
    qty: int = Field(default=1, ge=1)
    unit_price_paise: int | None = Field(default=None, ge=0)
    sac: str | None = Field(default=None, max_length=12)
    rate_percent: int | None = Field(default=None, ge=0, le=100)


class ComputedTaxLine(BaseModel):
    key: str
    description: str
    sac: str
    qty: int
    unit_price_paise: int
    taxable_paise: int
    rate_percent: int
    cgst_rate_percent: Decimal
    sgst_rate_percent: Decimal
    igst_rate_percent: Decimal
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    tax_paise: int
    total_paise: int


class HSNSummaryRow(BaseModel):
    sac: str
    rate_percent: int
    taxable_paise: int
    cgst_paise: int
    sgst_paise: int
    igst_paise: int
    total_tax_paise: int


class TaxComputationResult(BaseModel):
    gst_enabled: bool
    price_entry_mode: TaxPriceEntryMode
    rounding_mode: TaxRoundingMode
    is_intra_state: bool
    place_of_supply: str
    institute_state_code: str
    institute_state_name: str
    customer_state_code: str
    customer_state_name: str
    lines: list[ComputedTaxLine]
    hsn_summary: list[HSNSummaryRow]
    taxable_subtotal_paise: int
    cgst_total_paise: int
    sgst_total_paise: int
    igst_total_paise: int
    tax_total_paise: int
    pre_round_invoice_total_paise: int
    round_off_paise: int
    invoice_total_paise: int
    deposit_paise: int
    deposit_taxable: bool
    grand_total_paise: int
    invoice_amount_in_words: str
    amount_in_words: str


def _parse_tax_config(raw: TaxConfig | dict[str, Any]) -> TaxConfig:
    if isinstance(raw, TaxConfig):
        return raw
    return TaxConfig.model_validate(raw)


def _lookup_line_rule(tax_config: TaxConfig, key: str) -> TaxLineConfig:
    for line in tax_config.lines:
        if line.key == key:
            return line
    return tax_config.lines[0]


def _apply_proportional_discount(
    lines: list[TaxLineInput],
    discount_paise: int,
) -> list[tuple[TaxLineInput, int]]:
    if discount_paise <= 0 or not lines:
        return [(line, line.amount_paise) for line in lines]

    total_amount = sum(line.amount_paise for line in lines)
    if total_amount <= 0:
        return [(line, 0) for line in lines]

    capped_discount = min(discount_paise, total_amount)
    allocated = 0
    adjusted: list[tuple[TaxLineInput, int]] = []
    for idx, line in enumerate(lines):
        if idx == len(lines) - 1:
            line_discount = capped_discount - allocated
        else:
            line_discount = _round_half_up_decimal(
                Decimal(capped_discount) * Decimal(line.amount_paise) / Decimal(total_amount)
            )
            line_discount = min(line_discount, line.amount_paise, capped_discount - allocated)
            allocated += line_discount
        adjusted.append((line, max(0, line.amount_paise - line_discount)))
    return adjusted


def compute_gst_tax(
    *,
    tax_config: TaxConfig | dict[str, Any],
    lines: list[TaxLineInput],
    discount_paise: int = 0,
    deposit_paise: int = 0,
    customer_state_code: str | None = None,
    customer_state_name: str | None = None,
    customer_gstin: str | None = None,
) -> TaxComputationResult:
    """Compute GST taxes, CGST/SGST vs IGST split, HSN summary, rounding, and words."""
    cfg = _parse_tax_config(tax_config)
    validated_gstin = validate_gstin(customer_gstin)

    inst_code = cfg.state_code.strip().zfill(2)
    inst_name = cfg.state_name.strip() or INDIAN_STATE_CODES.get(inst_code, "Karnataka")
    cust_code, cust_name = _resolve_state_code(
        customer_state_code,
        customer_state_name,
        validated_gstin,
        inst_code,
        inst_name,
    )

    same_state = cust_code == inst_code
    is_intra_state = same_state and cfg.split_cgst_sgst_when_same_state
    place_of_supply = f"{cust_code} - {cust_name}"

    working_lines = list(lines)
    non_taxable_deposit = max(0, deposit_paise)
    if cfg.deposit_taxable and non_taxable_deposit > 0:
        working_lines.append(
            TaxLineInput(
                key="deposit",
                description="Security Deposit (taxable)",
                amount_paise=non_taxable_deposit,
                qty=1,
                unit_price_paise=non_taxable_deposit,
                sac=_lookup_line_rule(cfg, "rental").sac,
                rate_percent=_lookup_line_rule(cfg, "rental").rate_percent,
            )
        )
        non_taxable_deposit = 0

    adjusted_lines = _apply_proportional_discount(working_lines, discount_paise)

    computed_lines: list[ComputedTaxLine] = []
    hsn_buckets: dict[tuple[str, int], dict[str, int]] = defaultdict(
        lambda: {"taxable": 0, "cgst": 0, "sgst": 0, "igst": 0, "total_tax": 0}
    )

    for line, net_input_paise in adjusted_lines:
        rule = _lookup_line_rule(cfg, line.key)
        sac = line.sac or rule.sac
        rate = (
            (line.rate_percent if line.rate_percent is not None else rule.rate_percent)
            if cfg.gst_enabled
            else 0
        )

        if rate == 0 or net_input_paise == 0:
            taxable_paise = net_input_paise
            tax_paise = 0
        elif cfg.price_entry_mode == TaxPriceEntryMode.INCLUSIVE:
            taxable_paise = _round_half_up_decimal(
                (Decimal(net_input_paise) * Decimal(100)) / Decimal(100 + rate)
            )
            tax_paise = net_input_paise - taxable_paise
        else:
            taxable_paise = net_input_paise
            tax_paise = _round_half_up_decimal(
                (Decimal(taxable_paise) * Decimal(rate)) / Decimal(100)
            )

        if is_intra_state:
            half_rate = Decimal(rate) / Decimal(2)
            cgst_rate = half_rate
            sgst_rate = half_rate
            igst_rate = Decimal(0)
            cgst_paise = _round_half_up_decimal(Decimal(tax_paise) / Decimal(2))
            sgst_paise = tax_paise - cgst_paise
            igst_paise = 0
        else:
            cgst_rate = Decimal(0)
            sgst_rate = Decimal(0)
            igst_rate = Decimal(rate)
            cgst_paise = 0
            sgst_paise = 0
            igst_paise = tax_paise

        unit_price = (
            line.unit_price_paise
            if line.unit_price_paise is not None
            else _round_half_up_decimal(Decimal(taxable_paise) / Decimal(line.qty))
        )

        computed = ComputedTaxLine(
            key=line.key,
            description=line.description,
            sac=sac,
            qty=line.qty,
            unit_price_paise=unit_price,
            taxable_paise=taxable_paise,
            rate_percent=rate,
            cgst_rate_percent=cgst_rate,
            sgst_rate_percent=sgst_rate,
            igst_rate_percent=igst_rate,
            cgst_paise=cgst_paise,
            sgst_paise=sgst_paise,
            igst_paise=igst_paise,
            tax_paise=tax_paise,
            total_paise=taxable_paise + tax_paise,
        )
        computed_lines.append(computed)

        bucket = hsn_buckets[(sac, rate)]
        bucket["taxable"] += taxable_paise
        bucket["cgst"] += cgst_paise
        bucket["sgst"] += sgst_paise
        bucket["igst"] += igst_paise
        bucket["total_tax"] += tax_paise

    hsn_summary = [
        HSNSummaryRow(
            sac=sac,
            rate_percent=rate,
            taxable_paise=vals["taxable"],
            cgst_paise=vals["cgst"],
            sgst_paise=vals["sgst"],
            igst_paise=vals["igst"],
            total_tax_paise=vals["total_tax"],
        )
        for (sac, rate), vals in sorted(hsn_buckets.items())
    ]

    taxable_subtotal = sum(item.taxable_paise for item in computed_lines)
    cgst_total = sum(item.cgst_paise for item in computed_lines)
    sgst_total = sum(item.sgst_paise for item in computed_lines)
    igst_total = sum(item.igst_paise for item in computed_lines)
    tax_total = cgst_total + sgst_total + igst_total
    pre_round_invoice_total = taxable_subtotal + tax_total

    if cfg.rounding == TaxRoundingMode.NEAREST_RUPEE_ON_TOTAL:
        invoice_total = round_nearest_rupee_paise(pre_round_invoice_total)
        round_off_paise = invoice_total - pre_round_invoice_total
    else:
        invoice_total = pre_round_invoice_total
        round_off_paise = 0

    grand_total = invoice_total + non_taxable_deposit

    return TaxComputationResult(
        gst_enabled=cfg.gst_enabled,
        price_entry_mode=cfg.price_entry_mode,
        rounding_mode=cfg.rounding,
        is_intra_state=is_intra_state,
        place_of_supply=place_of_supply,
        institute_state_code=inst_code,
        institute_state_name=inst_name,
        customer_state_code=cust_code,
        customer_state_name=cust_name,
        lines=computed_lines,
        hsn_summary=hsn_summary,
        taxable_subtotal_paise=taxable_subtotal,
        cgst_total_paise=cgst_total,
        sgst_total_paise=sgst_total,
        igst_total_paise=igst_total,
        tax_total_paise=tax_total,
        pre_round_invoice_total_paise=pre_round_invoice_total,
        round_off_paise=round_off_paise,
        invoice_total_paise=invoice_total,
        deposit_paise=non_taxable_deposit,
        deposit_taxable=cfg.deposit_taxable,
        grand_total_paise=grand_total,
        invoice_amount_in_words=amount_in_words_inr(invoice_total),
        amount_in_words=amount_in_words_inr(grand_total),
    )


def compute_proportional_credit_note_tax(
    *,
    original_totals: dict[str, Any],
    refund_amount_paise: int,
) -> dict[str, int]:
    """Compute proportional taxable/tax breakdown for a credit note on a partial or full refund."""
    orig_grand = int(original_totals.get("grand_total_paise") or original_totals.get("invoice_total_paise") or 0)
    orig_invoice_total = int(original_totals.get("invoice_total_paise") or orig_grand)
    orig_taxable = int(original_totals.get("taxable_subtotal_paise") or orig_invoice_total)
    orig_cgst = int(original_totals.get("cgst_total_paise") or 0)
    orig_sgst = int(original_totals.get("sgst_total_paise") or 0)
    orig_igst = int(original_totals.get("igst_total_paise") or 0)
    orig_tax = orig_cgst + orig_sgst + orig_igst

    if orig_invoice_total <= 0 or refund_amount_paise <= 0:
        return {
            "taxable_subtotal_paise": refund_amount_paise,
            "cgst_total_paise": 0,
            "sgst_total_paise": 0,
            "igst_total_paise": 0,
            "tax_total_paise": 0,
            "round_off_paise": 0,
            "invoice_total_paise": refund_amount_paise,
            "grand_total_paise": refund_amount_paise,
        }

    # Cap credit-note tax base to invoice_total (deposit is non-taxable)
    taxable_portion_total = min(refund_amount_paise, orig_invoice_total)
    if taxable_portion_total == orig_invoice_total:
        return {
            "taxable_subtotal_paise": orig_taxable,
            "cgst_total_paise": orig_cgst,
            "sgst_total_paise": orig_sgst,
            "igst_total_paise": orig_igst,
            "tax_total_paise": orig_tax,
            "round_off_paise": int(original_totals.get("round_off_paise") or 0),
            "invoice_total_paise": orig_invoice_total,
            "grand_total_paise": refund_amount_paise,
        }

    ratio = Decimal(taxable_portion_total) / Decimal(orig_invoice_total)
    tax_total = _round_half_up_decimal(Decimal(orig_tax) * ratio)
    if orig_igst > 0 and orig_cgst == 0 and orig_sgst == 0:
        cgst = 0
        sgst = 0
        igst = tax_total
    else:
        cgst = _round_half_up_decimal(Decimal(tax_total) / Decimal(2))
        sgst = tax_total - cgst
        igst = 0
    taxable = max(0, taxable_portion_total - tax_total)
    return {
        "taxable_subtotal_paise": taxable,
        "cgst_total_paise": cgst,
        "sgst_total_paise": sgst,
        "igst_total_paise": igst,
        "tax_total_paise": tax_total,
        "round_off_paise": 0,
        "invoice_total_paise": taxable_portion_total,
        "grand_total_paise": refund_amount_paise,
    }
