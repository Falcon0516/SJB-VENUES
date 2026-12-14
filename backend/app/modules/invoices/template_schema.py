"""Invoice template JSON schema, validation, default GST template, and sample data."""

import copy
import json
import re
from enum import StrEnum
from typing import Any, Literal

from fastapi import status
from fastapi.encoders import jsonable_encoder
from pydantic import BaseModel, Field, ValidationError, field_validator, model_validator

from app.core.enums import ErrorCode, PaperSize
from app.core.errors import AppError

MAX_TEMPLATE_SECTIONS = 25
MAX_TEMPLATE_JSON_BYTES = 65_536

ALLOWED_INVOICE_FONTS = frozenset({"Inter", "Fraunces", "DejaVu Sans", "DejaVu Serif"})
ALLOWED_ACCENT_HEXES = frozenset(
    {
        "#B08D57",
        "#B88A44",
        "#C84A0A",
        "#E8590C",
        "#14233C",
        "#0F2238",
        "#0A1827",
        "#0D1829",
        "#14202E",
    }
)
HEX_COLOR_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")
UNSAFE_HTML_RE = re.compile(
    r"<\s*(script|iframe|object|embed|svg|style|link|meta)\b|javascript:|vbscript:|on[a-z]+\s*=|data:text/html",
    re.IGNORECASE,
)
SEQ_TOKEN_RE = re.compile(r"\{SEQ(?::\d+)?\}")


class InvoiceSectionType(StrEnum):
    HEADER = "header"
    TITLE = "title"
    META = "meta"
    BILL_TO = "bill_to"
    EVENT = "event"
    LINE_ITEMS = "line_items"
    TAX_BREAKDOWN = "tax_breakdown"
    DEPOSIT_NOTE = "deposit_note"
    TOTALS = "totals"
    BANK_DETAILS = "bank_details"
    TERMS = "terms"
    NOTES = "notes"
    SIGNATURE = "signature"
    QR = "qr"
    FOOTER = "footer"


def _assert_safe_text(value: str, field_name: str) -> str:
    if UNSAFE_HTML_RE.search(value):
        raise ValueError(f"Field '{field_name}' contains disallowed HTML or script content.")
    return value


def _walk_check_safe_strings(obj: Any, path: str = "template") -> None:
    if isinstance(obj, str):
        _assert_safe_text(obj, path)
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            _walk_check_safe_strings(item, f"{path}[{idx}]")
    elif isinstance(obj, dict):
        for k, v in obj.items():
            _walk_check_safe_strings(v, f"{path}.{k}")


class PageConfig(BaseModel):
    size: PaperSize = PaperSize.A4
    orientation: Literal["portrait", "landscape"] = "portrait"
    margins_mm: list[int] = Field(default_factory=lambda: [14, 14, 16, 14], min_length=4, max_length=4)

    @field_validator("margins_mm")
    @classmethod
    def validate_margins(cls, v: list[int]) -> list[int]:
        for margin in v:
            if margin < 5 or margin > 40:
                raise ValueError("Each margin in margins_mm must be between 5 and 40 mm.")
        return v


class ThemeConfig(BaseModel):
    font_family: str = "Inter"
    heading_font: str = "Fraunces"
    accent: str = "#B08D57"
    text: str = "#14202E"
    table_style: Literal["hairline", "striped", "bordered", "clean"] = "hairline"

    @field_validator("font_family", "heading_font")
    @classmethod
    def validate_font(cls, v: str) -> str:
        if v not in ALLOWED_INVOICE_FONTS:
            raise ValueError(
                f"Font '{v}' is not in the bundled fonts list: {sorted(ALLOWED_INVOICE_FONTS)}"
            )
        return v

    @field_validator("accent")
    @classmethod
    def validate_accent(cls, v: str) -> str:
        upper = v.upper()
        if upper not in ALLOWED_ACCENT_HEXES:
            raise ValueError(
                f"Accent '{v}' must belong to the curated palette: {sorted(ALLOWED_ACCENT_HEXES)}"
            )
        return upper

    @field_validator("text")
    @classmethod
    def validate_text_hex(cls, v: str) -> str:
        if not HEX_COLOR_RE.match(v):
            raise ValueError("Text color must be a #RRGGBB hex string.")
        return v.upper()


class NumberingConfig(BaseModel):
    pattern: str = Field(default="SJB/{FY}/{SEQ:5}", min_length=5, max_length=64)
    credit_note_pattern: str = Field(default="SJB/CN/{FY}/{SEQ:5}", min_length=5, max_length=64)

    @field_validator("pattern", "credit_note_pattern")
    @classmethod
    def validate_pattern(cls, v: str) -> str:
        if not SEQ_TOKEN_RE.search(v):
            raise ValueError("Numbering pattern must include a {SEQ} or {SEQ:n} token.")
        if not re.match(r"^[A-Za-z0-9/{}:_-]+$", v):
            raise ValueError("Numbering pattern contains invalid characters.")
        return v


class WatermarkConfig(BaseModel):
    enabled: bool = False
    text: str = Field(default="PAID", max_length=32)
    opacity: float = Field(default=0.06, ge=0.01, le=0.35)


class InvoiceSectionConfig(BaseModel):
    id: str = Field(min_length=1, max_length=64, pattern=r"^[a-zA-Z0-9_-]+$")
    type: InvoiceSectionType
    enabled: bool = True
    order: int = Field(ge=1, le=100)
    label: str | None = Field(default=None, max_length=160)
    text: str | None = Field(default=None, max_length=2000)
    fields: list[str] | None = Field(default=None, max_length=20)
    columns: list[str] | None = Field(default=None, max_length=15)
    options: dict[str, Any] = Field(default_factory=dict)
    show_hsn_summary: bool | None = None
    show_amount_in_words: bool | None = None
    show_round_off: bool | None = None
    image_media_id: str | None = Field(default=None, max_length=128)
    encodes: str | None = Field(default=None, max_length=64)


class InvoiceTemplateDefinition(BaseModel):
    page: PageConfig = Field(default_factory=PageConfig)
    theme: ThemeConfig = Field(default_factory=ThemeConfig)
    numbering: NumberingConfig = Field(default_factory=NumberingConfig)
    sections: list[InvoiceSectionConfig] = Field(min_length=2, max_length=MAX_TEMPLATE_SECTIONS)
    watermark: WatermarkConfig = Field(default_factory=WatermarkConfig)
    labels: dict[str, str] = Field(default_factory=dict, max_length=40)
    account_notes: str = Field(
        default="Default GST tax invoice template — to be confirmed with the college accounts office.",
        max_length=300,
    )

    @model_validator(mode="after")
    def validate_sections_and_safety(self) -> "InvoiceTemplateDefinition":
        seen_ids: set[str] = set()
        present_types: set[InvoiceSectionType] = set()
        enabled_types: set[InvoiceSectionType] = set()

        for section in self.sections:
            if section.id in seen_ids:
                raise ValueError(f"Duplicate section id '{section.id}'.")
            seen_ids.add(section.id)
            present_types.add(section.type)
            if section.enabled:
                enabled_types.add(section.type)

        required = {InvoiceSectionType.LINE_ITEMS, InvoiceSectionType.TOTALS}
        missing = required - present_types
        if missing:
            raise ValueError(
                f"Template must contain required sections: {sorted(m.value for m in missing)}"
            )
        disabled_required = required - enabled_types
        if disabled_required:
            raise ValueError(
                f"Required sections must remain enabled: {sorted(m.value for m in disabled_required)}"
            )

        for k, v in self.labels.items():
            if len(k) > 64 or len(v) > 160:
                raise ValueError(f"Label entry '{k}' exceeds allowed length.")

        _walk_check_safe_strings(self.model_dump(mode="json"))
        return self


DEFAULT_INVOICE_TEMPLATE_DICT: dict[str, Any] = {
    "page": {"size": "A4", "orientation": "portrait", "margins_mm": [14, 14, 16, 14]},
    "theme": {
        "font_family": "Inter",
        "heading_font": "Fraunces",
        "accent": "#B08D57",
        "text": "#14202E",
        "table_style": "hairline",
    },
    "numbering": {
        "pattern": "SJB/{FY}/{SEQ:5}",
        "credit_note_pattern": "SJB/CN/{FY}/{SEQ:5}",
    },
    "sections": [
        {
            "id": "header",
            "type": "header",
            "enabled": True,
            "order": 1,
            "options": {"show_logo": True, "logo_align": "left", "show_address": True, "show_gstin": True},
        },
        {"id": "title", "type": "title", "enabled": True, "order": 2, "label": "TAX INVOICE"},
        {
            "id": "meta",
            "type": "meta",
            "enabled": True,
            "order": 3,
            "fields": [
                "invoice_number",
                "invoice_date",
                "booking_reference",
                "payment_reference",
                "place_of_supply",
            ],
        },
        {
            "id": "billto",
            "type": "bill_to",
            "enabled": True,
            "order": 4,
            "label": "Billed to",
            "fields": ["name", "organisation", "address", "gstin", "phone", "email"],
        },
        {
            "id": "event",
            "type": "event",
            "enabled": True,
            "order": 5,
            "label": "Event details",
            "fields": ["venue", "date_time", "event_name", "attendees"],
        },
        {
            "id": "items",
            "type": "line_items",
            "enabled": True,
            "order": 6,
            "columns": ["description", "sac", "qty", "rate", "taxable", "tax_rate", "amount"],
        },
        {
            "id": "tax",
            "type": "tax_breakdown",
            "enabled": True,
            "order": 7,
            "show_hsn_summary": True,
        },
        {
            "id": "deposit",
            "type": "deposit_note",
            "enabled": True,
            "order": 8,
            "label": "Refundable security deposit (not part of taxable value)",
        },
        {
            "id": "totals",
            "type": "totals",
            "enabled": True,
            "order": 9,
            "show_amount_in_words": True,
            "show_round_off": True,
        },
        {
            "id": "bank",
            "type": "bank_details",
            "enabled": False,
            "order": 10,
            "fields": ["account_name", "account_number", "ifsc", "bank_name"],
        },
        {
            "id": "terms",
            "type": "terms",
            "enabled": True,
            "order": 11,
            "text": (
                "1. Security deposit is refundable after event inspection per campus policy. "
                "2. Cancellations and rescheduling are governed by published SJBIT Venue Hub tiers. "
                "3. Subject to Bengaluru jurisdiction."
            ),
        },
        {"id": "notes", "type": "notes", "enabled": False, "order": 12, "text": ""},
        {
            "id": "signature",
            "type": "signature",
            "enabled": True,
            "order": 13,
            "label": "Authorised signatory",
            "image_media_id": None,
        },
        {"id": "qr", "type": "qr", "enabled": True, "order": 14, "encodes": "verification_url"},
        {
            "id": "footer",
            "type": "footer",
            "enabled": True,
            "order": 15,
            "text": "This is a computer-generated invoice issued by SJB Institute of Technology.",
        },
    ],
    "watermark": {"enabled": False, "text": "PAID", "opacity": 0.06},
    "labels": {
        "invoice_number": "Invoice No.",
        "invoice_date": "Date",
        "booking_reference": "Booking Ref.",
        "payment_reference": "Payment Ref.",
        "place_of_supply": "Place of Supply",
    },
    "account_notes": "Default, to be confirmed with the college accounts office.",
}


def get_default_template_definition() -> InvoiceTemplateDefinition:
    return InvoiceTemplateDefinition.model_validate(copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT))


def validate_template_definition(raw: dict[str, Any]) -> InvoiceTemplateDefinition:
    """Strictly validate an invoice template definition, raising TEMPLATE_INVALID on error."""
    try:
        serialized = json.dumps(raw)
    except TypeError as exc:
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            "Invoice template must be JSON-serializable.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    if len(serialized.encode("utf-8")) > MAX_TEMPLATE_JSON_BYTES:
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            "Invoice template definition exceeds maximum size limit.",
            details={"max_bytes": MAX_TEMPLATE_JSON_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    try:
        return InvoiceTemplateDefinition.model_validate(raw)
    except ValidationError as exc:
        safe_errors = jsonable_encoder(
            exc.errors(include_url=False),
            custom_encoder={Exception: lambda e: str(e)},
        )
        raise AppError(
            ErrorCode.TEMPLATE_INVALID,
            "Invoice template definition is invalid.",
            details={"errors": safe_errors},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc


_LEGACY_BLOCK_TYPE_MAP: dict[str, InvoiceSectionType] = {
    "institution_header": InvoiceSectionType.HEADER,
    "invoice_meta": InvoiceSectionType.META,
    "bill_to": InvoiceSectionType.BILL_TO,
    "venue_event": InvoiceSectionType.EVENT,
    "line_items": InvoiceSectionType.LINE_ITEMS,
    "tax_breakdown": InvoiceSectionType.TAX_BREAKDOWN,
    "deposit_section": InvoiceSectionType.DEPOSIT_NOTE,
    "totals": InvoiceSectionType.TOTALS,
    "payment_details": InvoiceSectionType.NOTES,
    "terms": InvoiceSectionType.TERMS,
    "signature": InvoiceSectionType.SIGNATURE,
    "qr": InvoiceSectionType.QR,
    "footer": InvoiceSectionType.FOOTER,
}


def normalize_template_definition(raw: dict[str, Any]) -> InvoiceTemplateDefinition:
    """Parse canonical template JSON or gracefully upgrade legacy A01 seed 'blocks' format."""
    if "sections" in raw:
        return validate_template_definition(raw)

    if "blocks" in raw and isinstance(raw["blocks"], list):
        default_def = copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT)
        margins = raw.get("margins_mm")
        if isinstance(margins, dict):
            default_def["page"]["margins_mm"] = [
                int(margins.get("top", 14)),
                int(margins.get("right", 14)),
                int(margins.get("bottom", 16)),
                int(margins.get("left", 14)),
            ]
        if raw.get("paper_size") in ("A4", "Letter"):
            default_def["page"]["size"] = raw["paper_size"]
        if raw.get("accent_color") in ALLOWED_ACCENT_HEXES:
            default_def["theme"]["accent"] = raw["accent_color"]
        if isinstance(raw.get("watermark_paid"), bool):
            default_def["watermark"]["enabled"] = raw["watermark_paid"]

        block_overrides: dict[InvoiceSectionType, dict[str, Any]] = {}
        for block in raw["blocks"]:
            if not isinstance(block, dict):
                continue
            mapped_type = _LEGACY_BLOCK_TYPE_MAP.get(str(block.get("key", "")))
            if mapped_type is not None:
                block_overrides[mapped_type] = block

        for section in default_def["sections"]:
            sec_type = InvoiceSectionType(section["type"])
            if sec_type in block_overrides:
                ov = block_overrides[sec_type]
                if "enabled" in ov:
                    section["enabled"] = bool(ov["enabled"])
                if ov.get("label") and sec_type not in (InvoiceSectionType.HEADER, InvoiceSectionType.META):
                    section["label"] = str(ov["label"])

        return validate_template_definition(default_def)

    return validate_template_definition(raw)


def build_sample_invoice_data() -> dict[str, Any]:
    """Return realistic SJBIT worked-example sample data for template designer live previews."""
    return {
        "kind": "tax_invoice",
        "invoice_number": "SJB/2026-27/00001",
        "invoice_date": "10 Dec 2026",
        "booking_reference": "VH-2026-0042",
        "payment_reference": "pay_mock_9f8e7d6c5b4a",
        "payment_method": "UPI",
        "paid_at": "10 Dec 2026, 11:45 AM IST",
        "place_of_supply": "29 - Karnataka",
        "is_intra_state": True,
        "institution": {
            "legal_name": "SJB Institute of Technology",
            "short_name": "SJBIT",
            "gstin": "GSTIN: to be added",
            "address": "No. 67, BGS Health & Education City, Uttarahalli Road, Kengeri, Bengaluru 560060",
            "state_code": "29",
            "state_name": "Karnataka",
            "email": "venues@sjbit.edu.in",
            "phone": "+91-80-28612445",
            "logo_url": None,
        },
        "bill_to": {
            "name": "Bengaluru Tech Summit Org",
            "organisation": "Karnataka Tech Association",
            "address": "42 Residency Road, Ashok Nagar, Bengaluru 560025, Karnataka",
            "gstin": "29AADCB2230M1ZP",
            "phone": "+919900000001",
            "email": "renter.org@example.com",
            "state_code": "29",
            "state_name": "Karnataka",
        },
        "event": {
            "venue": "Main Auditorium",
            "date_time": "12 Dec 2026, 09:00 AM – 03:00 PM IST (6 hours)",
            "event_name": "Karnataka Systems & Cloud Conclave 2026",
            "attendees": 650,
        },
        "bank_details": {
            "account_name": "SJB Institute of Technology — Venue Account",
            "account_number": "00000000000000 (to be confirmed)",
            "ifsc": "SBIN0000000",
            "bank_name": "State Bank of India, Kengeri Branch",
        },
        "line_items": [
            {
                "key": "rental",
                "description": "Main Auditorium — Half-day venue rental + 15% Saturday surcharge",
                "sac": "997212",
                "qty": 1,
                "unit_price_paise": 3_450_000,
                "taxable_paise": 3_450_000,
                "rate_percent": 18,
                "cgst_rate_percent": "9",
                "sgst_rate_percent": "9",
                "igst_rate_percent": "0",
                "cgst_paise": 310_500,
                "sgst_paise": 310_500,
                "igst_paise": 0,
                "tax_paise": 621_000,
                "total_paise": 4_071_000,
            },
            {
                "key": "addons",
                "description": "Extra Banquet Chairs (25 x Rs 25)",
                "sac": "997319",
                "qty": 25,
                "unit_price_paise": 2_500,
                "taxable_paise": 62_500,
                "rate_percent": 18,
                "cgst_rate_percent": "9",
                "sgst_rate_percent": "9",
                "igst_rate_percent": "0",
                "cgst_paise": 5_625,
                "sgst_paise": 5_625,
                "igst_paise": 0,
                "tax_paise": 11_250,
                "total_paise": 73_750,
            },
            {
                "key": "cleaning",
                "description": "Post-event auditorium cleaning charges",
                "sac": "998533",
                "qty": 1,
                "unit_price_paise": 200_000,
                "taxable_paise": 200_000,
                "rate_percent": 18,
                "cgst_rate_percent": "9",
                "sgst_rate_percent": "9",
                "igst_rate_percent": "0",
                "cgst_paise": 18_000,
                "sgst_paise": 18_000,
                "igst_paise": 0,
                "tax_paise": 36_000,
                "total_paise": 236_000,
            },
        ],
        "hsn_summary": [
            {
                "sac": "997212",
                "rate_percent": 18,
                "taxable_paise": 3_450_000,
                "cgst_paise": 310_500,
                "sgst_paise": 310_500,
                "igst_paise": 0,
                "total_tax_paise": 621_000,
            },
            {
                "sac": "997319",
                "rate_percent": 18,
                "taxable_paise": 62_500,
                "cgst_paise": 5_625,
                "sgst_paise": 5_625,
                "igst_paise": 0,
                "total_tax_paise": 11_250,
            },
            {
                "sac": "998533",
                "rate_percent": 18,
                "taxable_paise": 200_000,
                "cgst_paise": 18_000,
                "sgst_paise": 18_000,
                "igst_paise": 0,
                "total_tax_paise": 36_000,
            },
        ],
        "totals": {
            "taxable_subtotal_paise": 3_712_500,
            "cgst_total_paise": 334_125,
            "sgst_total_paise": 334_125,
            "igst_total_paise": 0,
            "tax_total_paise": 668_250,
            "round_off_paise": 50,
            "invoice_total_paise": 4_380_800,
            "deposit_paise": 500_000,
            "grand_total_paise": 4_880_800,
            "invoice_amount_in_words": "Rupees Forty-Three Thousand Eight Hundred and Eight Only",
            "amount_in_words": "Rupees Forty-Eight Thousand Eight Hundred and Eight Only",
        },
        "verification_url": "http://localhost:8000/api/v1/invoices/verify/sample-preview",
        "credit_note_ref": None,
        "reissued_from": None,
    }
