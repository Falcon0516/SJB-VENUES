"""Invoice issuance, credit notes, reissue, verification, and template designer service."""

import base64
import copy
import hashlib
import hmac
import mimetypes
import re
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import (
    BookingStatus,
    ErrorCode,
    InvoiceKind,
    PaymentStatus,
    PermissionCode,
    UserRoleType,
    VersionedDocStatus,
)
from app.core.errors import AppError
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.payments import Invoice, InvoiceTemplate, Payment, Refund
from app.core.models.venues import Venue
from app.core.money import amount_in_words_inr
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.time import format_ist_display, to_ist, utc_now
from app.modules.audit import service as audit_service
from app.modules.invoices import repository
from app.modules.invoices.numbering import allocate_invoice_number
from app.modules.invoices.renderer import render_invoice_pdf
from app.modules.invoices.schemas import (
    BillToOverride,
    BookingInvoiceBundleResponse,
    InvoiceRead,
    InvoiceSummaryRead,
    InvoiceTemplatePreviewResponse,
    InvoiceTemplateRead,
    InvoiceVerifyResponse,
)
from app.modules.invoices.tax import (
    TaxLineInput,
    compute_gst_tax,
    compute_proportional_credit_note_tax,
    validate_gstin,
)
from app.modules.invoices.template_schema import (
    DEFAULT_INVOICE_TEMPLATE_DICT,
    InvoiceSectionType,
    InvoiceTemplateDefinition,
    build_sample_invoice_data,
    normalize_template_definition,
    validate_template_definition,
)
from app.modules.rbac import service as rbac_service
from app.modules.settings import service as settings_service


def build_verification_token(secret_key: str, invoice_id: uuid.UUID) -> str:
    sig = hmac.new(secret_key.encode("utf-8"), invoice_id.bytes, hashlib.sha256).hexdigest()[:20]
    return f"{invoice_id.hex}.{sig}"


def verify_verification_token(secret_key: str, token: str) -> uuid.UUID | None:
    hex_id, sep, sig = token.partition(".")
    if not sep or len(hex_id) != 32 or not sig:
        return None
    try:
        invoice_id = uuid.UUID(hex=hex_id)
    except ValueError:
        return None
    expected = hmac.new(secret_key.encode("utf-8"), invoice_id.bytes, hashlib.sha256).hexdigest()[
        :20
    ]
    if not hmac.compare_digest(expected, sig):
        return None
    return invoice_id


def _safe_filename(number: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", number).strip("_") or "invoice"


def _safe_optional_gstin(raw: Any) -> str | None:
    if not raw:
        return None
    try:
        return validate_gstin(str(raw))
    except ValueError:
        return None


_IMAGE_MIME_BY_EXT: dict[str, str] = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".gif": "image/gif",
    ".svg": "image/svg+xml",
    ".avif": "image/avif",
}


def _extract_public_media_key(url_or_key: str, settings: Settings) -> str | None:
    cleaned = url_or_key.strip()
    if not cleaned or cleaned.startswith("data:"):
        return None
    bucket_seg = f"/{settings.s3_bucket.strip('/')}/"
    for marker in (
        f"{settings.api_prefix.rstrip('/')}/public-media/",
        "/public-media/",
        bucket_seg,
    ):
        if marker in cleaned:
            key = cleaned.split(marker, 1)[1].split("?", 1)[0].lstrip("/")
            return key or None
    if not cleaned.startswith(("http://", "https://")):
        return cleaned.lstrip("/") or None
    return None


def _guess_image_mime(key: str, raw_bytes: bytes) -> str:
    ext = Path(key).suffix.lower()
    if ext in _IMAGE_MIME_BY_EXT:
        return _IMAGE_MIME_BY_EXT[ext]
    if raw_bytes.startswith(b"\x89PNG"):
        return "image/png"
    if raw_bytes.startswith(b"\xff\xd8"):
        return "image/jpeg"
    if raw_bytes.startswith(b"RIFF") and b"WEBP" in raw_bytes[:16]:
        return "image/webp"
    if raw_bytes.lstrip().startswith((b"<svg", b"<?xml")):
        return "image/svg+xml"
    guessed, _ = mimetypes.guess_type(key)
    return guessed or "image/png"


async def _resolve_media_data_uri(
    url_or_key: str | None,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
) -> str | None:
    if not url_or_key:
        return None
    cleaned = str(url_or_key).strip()
    if not cleaned:
        return None
    if cleaned.startswith("data:image/"):
        return cleaned
    key = _extract_public_media_key(cleaned, settings)
    if not key:
        return None
    try:
        raw_bytes = await adapters.storage.get_bytes(bucket=settings.s3_bucket, key=key)
        if not raw_bytes:
            return None
        mime = _guess_image_mime(key, raw_bytes)
        encoded = base64.b64encode(raw_bytes).decode("ascii")
        return f"data:{mime};base64,{encoded}"
    except Exception:
        return None


async def _attach_invoice_media_data_uris(
    data: dict[str, Any],
    tpl_def: InvoiceTemplateDefinition,
    *,
    branding_cfg: dict[str, Any] | None = None,
    adapters: AdapterRegistry,
    settings: Settings,
) -> dict[str, Any]:
    inst = data.get("institution")
    if not isinstance(inst, dict):
        inst = {}
        data["institution"] = inst

    if not inst.get("logo_data_uri"):
        logo_src = inst.get("logo_url") or (branding_cfg or {}).get("logo_url")
        if logo_src:
            logo_uri = await _resolve_media_data_uri(
                str(logo_src), adapters=adapters, settings=settings
            )
            if logo_uri:
                inst["logo_data_uri"] = logo_uri

    if not data.get("signature_data_uri"):
        sig_section = next(
            (s for s in tpl_def.sections if s.type == InvoiceSectionType.SIGNATURE),
            None,
        )
        sig_opts = sig_section.options if sig_section and isinstance(sig_section.options, dict) else {}
        sig_src = (
            data.get("signature_url")
            or (sig_section.image_media_id if sig_section else None)
            or sig_opts.get("signature_url")
            or sig_opts.get("image_url")
            or (branding_cfg or {}).get("signature_url")
        )
        if sig_src:
            sig_uri = await _resolve_media_data_uri(
                str(sig_src), adapters=adapters, settings=settings
            )
            if sig_uri:
                data["signature_data_uri"] = sig_uri
    return data


def extract_deposit_paise(price_snapshot: dict[str, Any] | None) -> int:
    snap = price_snapshot or {}
    if isinstance(snap.get("deposit_paise"), int):
        return max(0, int(snap["deposit_paise"]))
    deposit_obj = snap.get("deposit")
    if isinstance(deposit_obj, dict) and isinstance(deposit_obj.get("amount_paise"), int):
        return max(0, int(deposit_obj["amount_paise"]))
    totals_obj = snap.get("totals")
    if isinstance(totals_obj, dict) and isinstance(totals_obj.get("deposit_paise"), int):
        return max(0, int(totals_obj["deposit_paise"]))
    return 0


def _extract_lines_and_discount(
    booking: Booking,
    venue: Venue | None,
    addons: list[BookingAddon],
) -> tuple[list[TaxLineInput], int, int]:
    snap = booking.price_snapshot or {}
    deposit_paise = extract_deposit_paise(snap)
    discount_paise = max(
        0, int(snap.get("discounts_paise") or snap.get("discount_paise") or 0)
    )

    raw_lines = snap.get("lines")
    if isinstance(raw_lines, list) and raw_lines:
        parsed: list[TaxLineInput] = []
        for item in raw_lines:
            if not isinstance(item, dict):
                continue
            category = str(item.get("category") or item.get("key") or "rental")
            if category in ("deposit", "tax", "round_off", "discount"):
                continue
            key = "rental" if category == "surcharge" else category
            amt = int(item.get("amount_paise") or item.get("taxable_paise") or 0)
            if amt <= 0:
                continue
            raw_qty = item.get("qty") if item.get("qty") is not None else item.get("quantity")
            qty = 1
            if isinstance(raw_qty, int):
                qty = max(1, raw_qty)
            elif isinstance(raw_qty, str) and raw_qty.isdigit():
                qty = max(1, int(raw_qty))
            parsed.append(
                TaxLineInput(
                    key=key,
                    description=str(item.get("description") or item.get("label") or key.title()),
                    amount_paise=amt,
                    qty=qty,
                    unit_price_paise=(
                        int(item["unit_price_paise"])
                        if item.get("unit_price_paise") is not None and qty > 1
                        else amt
                    ),
                    sac=str(item["sac"]) if item.get("sac") else None,
                    rate_percent=(
                        int(item["rate_percent"]) if item.get("rate_percent") is not None else None
                    ),
                )
            )
        if parsed:
            return parsed, discount_paise, deposit_paise

    lines: list[TaxLineInput] = []
    venue_name = venue.name if venue else "Venue"
    rental_base = int(snap.get("rental_paise") or snap.get("base_rate_paise") or 0)
    surcharge = int(
        snap.get("surcharges_paise")
        or snap.get("surcharge_paise")
        or (int(snap.get("weekend_surcharge_paise") or 0) + int(snap.get("peak_surcharge_paise") or 0))
    )
    rental_total = rental_base + surcharge
    if rental_total > 0:
        lines.append(
            TaxLineInput(
                key="rental",
                description=f"{venue_name} rental charges",
                amount_paise=rental_total,
                qty=1,
                unit_price_paise=rental_total,
            )
        )

    addons_snap = int(snap.get("addons_paise") or snap.get("addons_total_paise") or 0)
    if addons:
        for addon in addons:
            if addon.total_paise > 0:
                lines.append(
                    TaxLineInput(
                        key="addons",
                        description=addon.addon_name_snapshot,
                        amount_paise=addon.total_paise,
                        qty=max(1, addon.qty),
                        unit_price_paise=addon.unit_price_paise,
                    )
                )
    elif addons_snap > 0:
        lines.append(
            TaxLineInput(
                key="addons",
                description="Add-ons and equipment",
                amount_paise=addons_snap,
                qty=1,
                unit_price_paise=addons_snap,
            )
        )

    cleaning_paise = int(snap.get("cleaning_paise") or (venue.cleaning_fee_paise if venue else 0))
    if cleaning_paise > 0:
        lines.append(
            TaxLineInput(
                key="cleaning",
                description="Cleaning charges",
                amount_paise=cleaning_paise,
                qty=1,
                unit_price_paise=cleaning_paise,
            )
        )

    if not lines:
        fallback_amount = max(0, int(booking.total_paise) - deposit_paise)
        lines.append(
            TaxLineInput(
                key="rental",
                description=f"{venue_name} booking charges",
                amount_paise=fallback_amount,
                qty=1,
                unit_price_paise=fallback_amount,
            )
        )

    return lines, discount_paise, deposit_paise


async def ensure_default_invoice_template(db: AsyncSession) -> InvoiceTemplate:
    """Return active published default invoice template, upgrading legacy seed shape if needed."""
    row = await repository.get_published_template(db, key="default")
    if row is None:
        row = InvoiceTemplate(
            key="default",
            version=1,
            status=VersionedDocStatus.PUBLISHED.value,
            definition=copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT),
            published_at=utc_now(),
        )
        db.add(row)
        await db.flush()
        return row

    if "sections" not in row.definition:
        normalized = normalize_template_definition(row.definition)
        row.definition = normalized.model_dump(mode="json")
        await db.flush()
    return row


async def _load_tax_branding_numbering(
    db: AsyncSession, redis: Redis
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    tax_cfg = await settings_service.get_setting_value(db, redis, "tax.config")
    numbering_cfg = await settings_service.get_setting_value(db, redis, "invoice.numbering")
    branding_cfg = await settings_service.get_setting_value(db, redis, "branding")
    contact_cfg = await settings_service.get_setting_value(db, redis, "contact.admin")
    merged_branding = {**branding_cfg, "contact": contact_cfg}
    return tax_cfg, numbering_cfg, merged_branding


def _build_bill_to(
    user: User | None,
    profile: Profile | None,
    override: BillToOverride | None = None,
) -> dict[str, Any]:
    base = {
        "name": (override.name if override and override.name else None) or (user.name if user else "Guest"),
        "organisation": (
            (override.organisation if override and override.organisation else None)
            or (profile.organisation if profile else None)
        ),
        "address": (
            (override.address if override and override.address else None)
            or (profile.billing_address if profile else None)
        ),
        "gstin": (
            (override.gstin if override and override.gstin else None)
            or (profile.gstin if profile else None)
        ),
        "phone": user.phone if user else None,
        "email": user.email if user else None,
        "state_code": (
            (override.state_code if override and override.state_code else None)
            or (profile.billing_state_code if profile else None)
        ),
        "state_name": (
            (override.state_name if override and override.state_name else None)
            or (profile.billing_state_name if profile else None)
        ),
    }
    return base


async def issue_for_payment(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    booking: Booking,
    payment: Payment,
) -> Invoice:
    """Issue and freeze a GST tax invoice PDF upon payment capture (idempotent per payment)."""
    existing = await repository.get_tax_invoice_for_payment(db, payment.id)
    if existing is not None:
        return existing

    _, user, profile, venue, addons = await repository.load_booking_invoice_context(db, booking.id)
    tpl_row = await ensure_default_invoice_template(db)
    tpl_def = normalize_template_definition(tpl_row.definition)
    tax_cfg, numbering_cfg, branding_cfg = await _load_tax_branding_numbering(db, redis)

    pattern = str(
        numbering_cfg.get("pattern")
        or tpl_def.numbering.pattern
        or "SJB/{FY}/{SEQ:5}"
    )
    fy_start_month = int(numbering_cfg.get("fy_start_month") or 4)
    now = utc_now()
    number, fy, _seq = await allocate_invoice_number(
        db,
        kind=InvoiceKind.TAX_INVOICE,
        pattern=pattern,
        fy_start_month=fy_start_month,
        issued_at=now,
    )

    lines, discount_paise, deposit_paise = _extract_lines_and_discount(booking, venue, addons)
    bill_to = _build_bill_to(user, profile)

    tax_result = compute_gst_tax(
        tax_config=tax_cfg,
        lines=lines,
        discount_paise=discount_paise,
        deposit_paise=deposit_paise,
        customer_state_code=bill_to.get("state_code"),
        customer_state_name=bill_to.get("state_name"),
        customer_gstin=_safe_optional_gstin(bill_to.get("gstin")),
    )

    invoice_id = new_uuid7()
    verify_token = build_verification_token(settings.secret_key, invoice_id)
    verify_url = (
        f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}/invoices/verify/{verify_token}"
    )

    contact_cfg = branding_cfg.get("contact") or {}
    phones = contact_cfg.get("phones") or ["+91-80-28612445"]
    inst_gstin = str(tax_cfg.get("gstin") or "").strip() or "GSTIN: to be added"

    totals_dict = {
        "taxable_subtotal_paise": tax_result.taxable_subtotal_paise,
        "cgst_total_paise": tax_result.cgst_total_paise,
        "sgst_total_paise": tax_result.sgst_total_paise,
        "igst_total_paise": tax_result.igst_total_paise,
        "tax_total_paise": tax_result.tax_total_paise,
        "round_off_paise": tax_result.round_off_paise,
        "invoice_total_paise": tax_result.invoice_total_paise,
        "deposit_paise": tax_result.deposit_paise,
        "grand_total_paise": tax_result.grand_total_paise,
        "invoice_amount_in_words": tax_result.invoice_amount_in_words,
        "amount_in_words": tax_result.amount_in_words,
    }

    event_title = (booking.event_details or {}).get("title") or (booking.event_details or {}).get("event_name") or "Booked Event"
    date_window = f"{format_ist_display(booking.starts_at)} – {to_ist(booking.ends_at).strftime('%I:%M %p IST')}"

    data_snapshot: dict[str, Any] = {
        "kind": InvoiceKind.TAX_INVOICE.value,
        "invoice_number": number,
        "invoice_date": to_ist(now).strftime("%d %b %Y"),
        "booking_reference": booking.reference,
        "payment_reference": payment.razorpay_payment_id or str(payment.id),
        "payment_method": (payment.method or payment.provider).upper(),
        "paid_at": format_ist_display(payment.captured_at or now),
        "place_of_supply": tax_result.place_of_supply,
        "is_intra_state": tax_result.is_intra_state,
        "institution": {
            "legal_name": tax_cfg.get("legal_name") or branding_cfg.get("institution_name") or "SJB Institute of Technology",
            "short_name": branding_cfg.get("short_name") or "SJBIT",
            "gstin": inst_gstin,
            "address": branding_cfg.get("address") or "Kengeri, Bengaluru 560060",
            "state_code": tax_result.institute_state_code,
            "state_name": tax_result.institute_state_name,
            "email": contact_cfg.get("email") or "venues@sjbit.edu.in",
            "phone": phones[0] if phones else "",
            "logo_url": branding_cfg.get("logo_url"),
        },
        "bill_to": bill_to,
        "event": {
            "venue": venue.name if venue else "Campus Venue",
            "date_time": date_window,
            "event_name": event_title,
            "attendees": booking.attendees,
        },
        "line_items": [line.model_dump(mode="json") for line in tax_result.lines],
        "hsn_summary": [row.model_dump(mode="json") for row in tax_result.hsn_summary],
        "totals": totals_dict,
        "verification_token": verify_token,
        "verification_url": verify_url,
        "credit_note_ref": None,
        "reissued_from": None,
    }

    await _attach_invoice_media_data_uris(
        data_snapshot,
        tpl_def,
        branding_cfg=branding_cfg,
        adapters=adapters,
        settings=settings,
    )
    rendered = render_invoice_pdf(tpl_def, data_snapshot, include_page1_png=False)
    pdf_key = f"invoices/{fy}/{_safe_filename(number)}.pdf"
    await adapters.storage.put_bytes(
        bucket=settings.s3_private_bucket,
        key=pdf_key,
        data=rendered.pdf_bytes,
        content_type="application/pdf",
    )

    invoice = Invoice(
        id=invoice_id,
        number=number,
        booking_id=booking.id,
        payment_id=payment.id,
        refund_id=None,
        kind=InvoiceKind.TAX_INVOICE.value,
        template_version=tpl_row.version,
        template_snapshot=tpl_def.model_dump(mode="json"),
        data_snapshot=data_snapshot,
        pdf_key=pdf_key,
        pdf_url=None,
        totals=totals_dict,
        issued_at=now,
    )
    db.add(invoice)
    await db.flush()

    await audit_service.log(
        db,
        None,
        "invoice.issued",
        "invoice",
        invoice.id,
        after={
            "number": invoice.number,
            "kind": invoice.kind,
            "booking_id": str(booking.id),
            "grand_total_paise": totals_dict["grand_total_paise"],
        },
    )
    return invoice


async def issue_credit_note_for_refund(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    booking: Booking,
    payment: Payment,
    refund: Refund,
    reason: str,
    actor: User | None = None,
) -> Invoice:
    """Issue a frozen GST credit note PDF referencing the original invoice for a refund."""
    existing = await repository.get_credit_note_for_refund(db, refund.id)
    if existing is not None:
        return existing

    original_inv = await repository.get_tax_invoice_for_payment(db, payment.id)
    if original_inv is None:
        original_inv = await repository.get_latest_tax_invoice_for_booking(db, booking.id)

    if original_inv is not None:
        tpl_def = normalize_template_definition(original_inv.template_snapshot)
        tpl_version = original_inv.template_version
        base_data = copy.deepcopy(original_inv.data_snapshot)
        orig_totals = dict(original_inv.totals)
        orig_number = original_inv.number
        orig_date = str(base_data.get("invoice_date") or to_ist(original_inv.issued_at).strftime("%d %b %Y"))
    else:
        tpl_row = await ensure_default_invoice_template(db)
        tpl_def = normalize_template_definition(tpl_row.definition)
        tpl_version = tpl_row.version
        base_data = build_sample_invoice_data()
        orig_totals = {"invoice_total_paise": payment.amount_paise, "grand_total_paise": payment.amount_paise}
        orig_number = payment.receipt or booking.reference
        orig_date = to_ist(payment.created_at).strftime("%d %b %Y")

    _, numbering_cfg, branding_cfg = await _load_tax_branding_numbering(db, redis)
    fy_start_month = int(numbering_cfg.get("fy_start_month") or 4)
    cn_pattern = tpl_def.numbering.credit_note_pattern or "SJB/CN/{FY}/{SEQ:5}"
    now = utc_now()
    cn_number, fy, _seq = await allocate_invoice_number(
        db,
        kind=InvoiceKind.CREDIT_NOTE,
        pattern=cn_pattern,
        fy_start_month=fy_start_month,
        issued_at=now,
    )

    cn_totals: dict[str, Any] = dict(
        compute_proportional_credit_note_tax(
            original_totals=orig_totals,
            refund_amount_paise=refund.amount_paise,
        )
    )
    from app.core.money import amount_in_words_inr

    cn_totals["invoice_amount_in_words"] = amount_in_words_inr(cn_totals["invoice_total_paise"])
    cn_totals["amount_in_words"] = amount_in_words_inr(cn_totals["grand_total_paise"])
    cn_totals["deposit_paise"] = 0

    is_intra = bool(base_data.get("is_intra_state", True))
    cn_id = new_uuid7()
    verify_token = build_verification_token(settings.secret_key, cn_id)
    verify_url = (
        f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}/invoices/verify/{verify_token}"
    )

    cn_data: dict[str, Any] = {
        **base_data,
        "kind": InvoiceKind.CREDIT_NOTE.value,
        "invoice_number": cn_number,
        "invoice_date": to_ist(now).strftime("%d %b %Y"),
        "payment_reference": refund.razorpay_refund_id or str(refund.id),
        "payment_method": "REFUND",
        "line_items": [
            {
                "key": "refund",
                "description": f"Refund against {orig_number} — {reason}",
                "sac": "997212",
                "qty": 1,
                "unit_price_paise": cn_totals["taxable_subtotal_paise"],
                "taxable_paise": cn_totals["taxable_subtotal_paise"],
                "rate_percent": 18 if cn_totals["tax_total_paise"] > 0 else 0,
                "cgst_paise": cn_totals["cgst_total_paise"],
                "sgst_paise": cn_totals["sgst_total_paise"],
                "igst_paise": cn_totals["igst_total_paise"],
                "tax_paise": cn_totals["tax_total_paise"],
                "total_paise": cn_totals["grand_total_paise"],
            }
        ],
        "hsn_summary": [
            {
                "sac": "997212",
                "rate_percent": 18 if cn_totals["tax_total_paise"] > 0 else 0,
                "taxable_paise": cn_totals["taxable_subtotal_paise"],
                "cgst_paise": cn_totals["cgst_total_paise"],
                "sgst_paise": cn_totals["sgst_total_paise"],
                "igst_paise": cn_totals["igst_total_paise"],
                "total_tax_paise": cn_totals["tax_total_paise"],
            }
        ],
        "totals": cn_totals,
        "verification_token": verify_token,
        "verification_url": verify_url,
        "credit_note_ref": {
            "original_invoice_id": str(original_inv.id) if original_inv else None,
            "original_invoice_number": orig_number,
            "original_invoice_date": orig_date,
            "reason": reason,
        },
        "reissued_from": None,
    }
    cn_data["is_intra_state"] = is_intra

    await _attach_invoice_media_data_uris(
        cn_data,
        tpl_def,
        branding_cfg=branding_cfg,
        adapters=adapters,
        settings=settings,
    )
    rendered = render_invoice_pdf(tpl_def, cn_data, include_page1_png=False)
    pdf_key = f"invoices/{fy}/{_safe_filename(cn_number)}.pdf"
    await adapters.storage.put_bytes(
        bucket=settings.s3_private_bucket,
        key=pdf_key,
        data=rendered.pdf_bytes,
        content_type="application/pdf",
    )

    cn_invoice = Invoice(
        id=cn_id,
        number=cn_number,
        booking_id=booking.id,
        payment_id=payment.id,
        refund_id=refund.id,
        kind=InvoiceKind.CREDIT_NOTE.value,
        template_version=tpl_version,
        template_snapshot=tpl_def.model_dump(mode="json"),
        data_snapshot=cn_data,
        pdf_key=pdf_key,
        pdf_url=None,
        totals=cn_totals,
        issued_at=now,
    )
    db.add(cn_invoice)
    await db.flush()

    await audit_service.log(
        db,
        actor,
        "invoice.credit_note_issued",
        "invoice",
        cn_invoice.id,
        after={
            "number": cn_invoice.number,
            "original_invoice": orig_number,
            "refund_id": str(refund.id),
            "amount_paise": refund.amount_paise,
        },
    )
    return cn_invoice


async def reissue_invoice(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    invoice_id: uuid.UUID,
    actor: User,
    reason: str,
    bill_to_override: BillToOverride | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> InvoiceRead:
    orig = await repository.get_invoice_by_id(db, invoice_id)
    if orig is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Invoice not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    booking, user, profile, venue, addons = await repository.load_booking_invoice_context(
        db, orig.booking_id
    )
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)

    tpl_row = await ensure_default_invoice_template(db)
    tpl_def = normalize_template_definition(tpl_row.definition)
    tax_cfg, numbering_cfg, branding_cfg = await _load_tax_branding_numbering(db, redis)
    fy_start_month = int(numbering_cfg.get("fy_start_month") or 4)
    pattern = str(numbering_cfg.get("pattern") or tpl_def.numbering.pattern or "SJB/{FY}/{SEQ:5}")

    now = utc_now()
    new_number, fy, _seq = await allocate_invoice_number(
        db,
        kind=InvoiceKind.TAX_INVOICE,
        pattern=pattern,
        fy_start_month=fy_start_month,
        issued_at=now,
    )

    lines, discount_paise, deposit_paise = _extract_lines_and_discount(booking, venue, addons)
    bill_to = _build_bill_to(user, profile, override=bill_to_override)
    tax_result = compute_gst_tax(
        tax_config=tax_cfg,
        lines=lines,
        discount_paise=discount_paise,
        deposit_paise=deposit_paise,
        customer_state_code=bill_to.get("state_code"),
        customer_state_name=bill_to.get("state_name"),
        customer_gstin=bill_to.get("gstin"),
    )

    new_id = new_uuid7()
    verify_token = build_verification_token(settings.secret_key, new_id)
    verify_url = (
        f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}/invoices/verify/{verify_token}"
    )
    totals_dict = {
        "taxable_subtotal_paise": tax_result.taxable_subtotal_paise,
        "cgst_total_paise": tax_result.cgst_total_paise,
        "sgst_total_paise": tax_result.sgst_total_paise,
        "igst_total_paise": tax_result.igst_total_paise,
        "tax_total_paise": tax_result.tax_total_paise,
        "round_off_paise": tax_result.round_off_paise,
        "invoice_total_paise": tax_result.invoice_total_paise,
        "deposit_paise": tax_result.deposit_paise,
        "grand_total_paise": tax_result.grand_total_paise,
        "invoice_amount_in_words": tax_result.invoice_amount_in_words,
        "amount_in_words": tax_result.amount_in_words,
    }

    new_data = copy.deepcopy(orig.data_snapshot)
    new_data.update(
        {
            "kind": InvoiceKind.TAX_INVOICE.value,
            "invoice_number": new_number,
            "invoice_date": to_ist(now).strftime("%d %b %Y"),
            "place_of_supply": tax_result.place_of_supply,
            "is_intra_state": tax_result.is_intra_state,
            "bill_to": bill_to,
            "line_items": [line.model_dump(mode="json") for line in tax_result.lines],
            "hsn_summary": [row.model_dump(mode="json") for row in tax_result.hsn_summary],
            "totals": totals_dict,
            "verification_token": verify_token,
            "verification_url": verify_url,
            "reissued_from": {
                "original_invoice_id": str(orig.id),
                "original_invoice_number": orig.number,
                "reason": reason,
            },
        }
    )

    await _attach_invoice_media_data_uris(
        new_data,
        tpl_def,
        branding_cfg=branding_cfg,
        adapters=adapters,
        settings=settings,
    )
    rendered = render_invoice_pdf(tpl_def, new_data, include_page1_png=False)
    pdf_key = f"invoices/{fy}/{_safe_filename(new_number)}.pdf"
    await adapters.storage.put_bytes(
        bucket=settings.s3_private_bucket,
        key=pdf_key,
        data=rendered.pdf_bytes,
        content_type="application/pdf",
    )

    reissued = Invoice(
        id=new_id,
        number=new_number,
        booking_id=orig.booking_id,
        payment_id=orig.payment_id,
        refund_id=None,
        kind=InvoiceKind.TAX_INVOICE.value,
        template_version=tpl_row.version,
        template_snapshot=tpl_def.model_dump(mode="json"),
        data_snapshot=new_data,
        pdf_key=pdf_key,
        pdf_url=None,
        totals=totals_dict,
        issued_at=now,
    )
    db.add(reissued)
    await db.flush()

    await audit_service.log(
        db,
        actor,
        "invoice.reissued",
        "invoice",
        reissued.id,
        before={"original_invoice_id": str(orig.id), "original_number": orig.number},
        after={"new_number": reissued.number, "reason": reason},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(reissued)
    return await _to_invoice_read(settings, adapters, reissued)


async def _to_invoice_read(
    settings: Settings,
    adapters: AdapterRegistry,
    inv: Invoice,
) -> InvoiceRead:
    signed_url: str | None = None
    if inv.pdf_key:
        signed_url = await adapters.storage.presign_get(
            bucket=settings.s3_private_bucket,
            key=inv.pdf_key,
            expires_in=300,
        )
    else:
        signed_url = (
            f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}"
            f"/bookings/{inv.booking_id}/invoice/pdf"
        )
    verify_url = str((inv.data_snapshot or {}).get("verification_url") or "") or None
    return InvoiceRead(
        id=inv.id,
        number=inv.number,
        booking_id=inv.booking_id,
        payment_id=inv.payment_id,
        refund_id=inv.refund_id,
        kind=inv.kind,
        template_version=inv.template_version,
        totals=dict(inv.totals),
        issued_at=inv.issued_at,
        pdf_url=signed_url,
        verification_url=verify_url,
        data_snapshot=dict(inv.data_snapshot),
    )


async def get_booking_invoice_bundle(
    db: AsyncSession,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    booking_id: uuid.UUID,
    user: User,
) -> BookingInvoiceBundleResponse:
    booking, _, _, _, _ = await repository.load_booking_invoice_context(db, booking_id)
    if booking is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Booking not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    if booking.user_id != user.id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You do not have permission to view this booking's invoice.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    rows = await repository.list_booking_invoices(db, booking_id)
    tax_invoices = [r for r in rows if r.kind == InvoiceKind.TAX_INVOICE.value]
    if not tax_invoices:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Invoice has not been issued for this booking yet.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    credit_notes = [r for r in rows if r.kind == InvoiceKind.CREDIT_NOTE.value]
    main_inv = await _to_invoice_read(settings, adapters, tax_invoices[0])
    cn_reads = [await _to_invoice_read(settings, adapters, cn) for cn in credit_notes]
    return BookingInvoiceBundleResponse(invoice=main_inv, credit_notes=cn_reads)


async def list_staff_invoices(
    db: AsyncSession,
    *,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    kind: str | None = None,
    booking_id: uuid.UUID | None = None,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[InvoiceSummaryRead]:
    cursor_issued_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_issued_at = datetime.fromisoformat(str(decoded["issued_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_staff_invoices(
        db,
        from_dt=from_dt,
        to_dt=to_dt,
        kind=kind,
        booking_id=booking_id,
        cursor_issued_at=cursor_issued_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last = page_rows[-1]
        next_cursor = encode_cursor({"issued_at": last.issued_at.isoformat(), "id": str(last.id)})

    return CursorPage[InvoiceSummaryRead](
        items=[InvoiceSummaryRead.model_validate(r) for r in page_rows],
        next_cursor=next_cursor,
    )


async def get_staff_invoice_detail(
    db: AsyncSession,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    invoice_id: uuid.UUID,
) -> InvoiceRead:
    inv = await repository.get_invoice_by_id(db, invoice_id)
    if inv is None:
        raise AppError(ErrorCode.NOT_FOUND, "Invoice not found.", status_code=404)
    return await _to_invoice_read(settings, adapters, inv)


async def _read_setting_or_db(
    db: AsyncSession, redis: Redis | None, key: str
) -> dict[str, Any]:
    val = (
        await settings_service.get_setting_value(db, redis, key)
        if redis is not None
        else (await settings_service.get_setting_detail(db, key)).value
    )
    return dict(val) if isinstance(val, dict) else {}


async def _build_fallback_booking_snapshot(
    db: AsyncSession,
    settings: Settings,
    *,
    redis: Redis | None = None,
    booking: Booking,
    user: User | None,
    profile: Profile | None,
    venue: Venue | None,
    addons: list[BookingAddon],
    invoice_id: uuid.UUID,
    invoice_number: str,
    issued_at: datetime,
    payment: Payment | None = None,
    kind: str = InvoiceKind.TAX_INVOICE.value,
    raw_totals: dict[str, Any] | None = None,
    credit_note_ref: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Build a complete invoice data_snapshot when an invoice row lacks full template keys."""
    tax_cfg = await _read_setting_or_db(db, redis, "tax.config")
    branding_cfg = await _read_setting_or_db(db, redis, "branding")
    contact_cfg = await _read_setting_or_db(db, redis, "contact.admin")
    merged_branding = {**branding_cfg, "contact": contact_cfg}

    lines, discount_paise, deposit_paise = _extract_lines_and_discount(booking, venue, addons)
    bill_to = _build_bill_to(user, profile)
    tax_result = compute_gst_tax(
        tax_config=tax_cfg,
        lines=lines,
        discount_paise=discount_paise,
        deposit_paise=deposit_paise,
        customer_state_code=bill_to.get("state_code"),
        customer_state_name=bill_to.get("state_name"),
        customer_gstin=_safe_optional_gstin(bill_to.get("gstin")),
    )

    if kind == InvoiceKind.CREDIT_NOTE.value:
        refund_paise = int((raw_totals or {}).get("refund_paise") or booking.total_paise)
        cn_totals = compute_proportional_credit_note_tax(
            original_totals={
                "taxable_subtotal_paise": tax_result.taxable_subtotal_paise,
                "cgst_total_paise": tax_result.cgst_total_paise,
                "sgst_total_paise": tax_result.sgst_total_paise,
                "igst_total_paise": tax_result.igst_total_paise,
                "tax_total_paise": tax_result.tax_total_paise,
                "round_off_paise": tax_result.round_off_paise,
                "invoice_total_paise": tax_result.invoice_total_paise,
                "grand_total_paise": tax_result.grand_total_paise,
            },
            refund_amount_paise=refund_paise,
        )
        totals_dict: dict[str, Any] = {
            **cn_totals,
            "deposit_paise": 0,
            "invoice_amount_in_words": amount_in_words_inr(cn_totals["invoice_total_paise"]),
            "amount_in_words": amount_in_words_inr(cn_totals["grand_total_paise"]),
        }
        line_items_payload = [
            {
                "key": "refund",
                "description": f"Refund against {booking.reference}",
                "sac": "997212",
                "qty": 1,
                "unit_price_paise": totals_dict["taxable_subtotal_paise"],
                "taxable_paise": totals_dict["taxable_subtotal_paise"],
                "rate_percent": 18 if totals_dict["tax_total_paise"] > 0 else 0,
                "cgst_paise": totals_dict["cgst_total_paise"],
                "sgst_paise": totals_dict["sgst_total_paise"],
                "igst_paise": totals_dict["igst_total_paise"],
                "tax_paise": totals_dict["tax_total_paise"],
                "total_paise": totals_dict["grand_total_paise"],
            }
        ]
        hsn_payload = [
            {
                "sac": "997212",
                "rate_percent": 18 if totals_dict["tax_total_paise"] > 0 else 0,
                "taxable_paise": totals_dict["taxable_subtotal_paise"],
                "cgst_paise": totals_dict["cgst_total_paise"],
                "sgst_paise": totals_dict["sgst_total_paise"],
                "igst_paise": totals_dict["igst_total_paise"],
                "total_tax_paise": totals_dict["tax_total_paise"],
            }
        ]
    else:
        totals_dict = {
            "taxable_subtotal_paise": tax_result.taxable_subtotal_paise,
            "cgst_total_paise": tax_result.cgst_total_paise,
            "sgst_total_paise": tax_result.sgst_total_paise,
            "igst_total_paise": tax_result.igst_total_paise,
            "tax_total_paise": tax_result.tax_total_paise,
            "round_off_paise": tax_result.round_off_paise,
            "invoice_total_paise": tax_result.invoice_total_paise,
            "deposit_paise": tax_result.deposit_paise,
            "grand_total_paise": tax_result.grand_total_paise,
            "invoice_amount_in_words": tax_result.invoice_amount_in_words,
            "amount_in_words": tax_result.amount_in_words,
        }
        line_items_payload = [line.model_dump(mode="json") for line in tax_result.lines]
        hsn_payload = [row.model_dump(mode="json") for row in tax_result.hsn_summary]

    verify_token = build_verification_token(settings.secret_key, invoice_id)
    verify_url = (
        f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}/invoices/verify/{verify_token}"
    )
    phones = contact_cfg.get("phones") or ["+91-80-28612445"]
    inst_gstin = str(tax_cfg.get("gstin") or "").strip() or "GSTIN: to be added"
    event_title = (
        (booking.event_details or {}).get("title")
        or (booking.event_details or {}).get("event_name")
        or "Booked Event"
    )
    date_window = (
        f"{format_ist_display(booking.starts_at)} – "
        f"{to_ist(booking.ends_at).strftime('%I:%M %p IST')}"
    )

    return {
        "kind": kind,
        "invoice_number": invoice_number,
        "invoice_date": to_ist(issued_at).strftime("%d %b %Y"),
        "booking_reference": booking.reference,
        "payment_reference": (
            (payment.razorpay_payment_id or str(payment.id))
            if payment is not None
            else booking.reference
        ),
        "payment_method": (
            (payment.method or payment.provider).upper() if payment is not None else "BOOKING"
        ),
        "paid_at": format_ist_display(
            payment.captured_at if payment and payment.captured_at else issued_at
        ),
        "place_of_supply": tax_result.place_of_supply,
        "is_intra_state": tax_result.is_intra_state,
        "institution": {
            "legal_name": (
                tax_cfg.get("legal_name")
                or merged_branding.get("institution_name")
                or "SJB Institute of Technology"
            ),
            "short_name": merged_branding.get("short_name") or "SJBIT",
            "gstin": inst_gstin,
            "address": merged_branding.get("address") or "Kengeri, Bengaluru 560060",
            "state_code": tax_result.institute_state_code,
            "state_name": tax_result.institute_state_name,
            "email": contact_cfg.get("email") or "venues@sjbit.edu.in",
            "phone": phones[0] if phones else "",
            "logo_url": merged_branding.get("logo_url"),
        },
        "bill_to": bill_to,
        "event": {
            "venue": venue.name if venue else "Campus Venue",
            "date_time": date_window,
            "event_name": event_title,
            "attendees": booking.attendees,
        },
        "line_items": line_items_payload,
        "hsn_summary": hsn_payload,
        "totals": totals_dict,
        "verification_token": verify_token,
        "verification_url": verify_url,
        "credit_note_ref": credit_note_ref,
        "reissued_from": None,
    }


def _snapshot_is_complete(snap: dict[str, Any] | None) -> bool:
    if not isinstance(snap, dict):
        return False
    totals = snap.get("totals")
    inst = snap.get("institution")
    return (
        isinstance(totals, dict)
        and "grand_total_paise" in totals
        and isinstance(inst, dict)
        and "legal_name" in inst
        and isinstance(snap.get("line_items"), list)
    )


async def get_invoice_pdf_bytes(
    db: AsyncSession,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    invoice_id: uuid.UUID,
    redis: Redis | None = None,
) -> tuple[str, bytes]:
    inv = await repository.get_invoice_by_id(db, invoice_id)
    if inv is None:
        raise AppError(ErrorCode.NOT_FOUND, "Invoice not found.", status_code=404)
    if inv.pdf_key:
        try:
            data = await adapters.storage.get_bytes(
                bucket=settings.s3_private_bucket, key=inv.pdf_key
            )
            return inv.number, data
        except Exception:
            pass
    tpl_def = (
        normalize_template_definition(inv.template_snapshot)
        if inv.template_snapshot
        else normalize_template_definition((await ensure_default_invoice_template(db)).definition)
    )
    render_data = copy.deepcopy(inv.data_snapshot) if isinstance(inv.data_snapshot, dict) else {}
    if not _snapshot_is_complete(render_data):
        booking, user, profile, venue, addons = await repository.load_booking_invoice_context(
            db, inv.booking_id
        )
        if booking is not None:
            payment: Payment | None = None
            if inv.payment_id is not None:
                payment = (
                    await db.execute(select(Payment).where(Payment.id == inv.payment_id))
                ).scalar_one_or_none()
            cn_ref: dict[str, Any] | None = None
            if inv.kind == InvoiceKind.CREDIT_NOTE.value:
                orig_num = str((inv.data_snapshot or {}).get("original_invoice") or booking.reference)
                cn_ref = {
                    "original_invoice_id": None,
                    "original_invoice_number": orig_num,
                    "original_invoice_date": to_ist(inv.issued_at).strftime("%d %b %Y"),
                    "reason": "Refund issued",
                }
            render_data = await _build_fallback_booking_snapshot(
                db,
                settings,
                redis=redis,
                booking=booking,
                user=user,
                profile=profile,
                venue=venue,
                addons=addons,
                invoice_id=inv.id,
                invoice_number=inv.number,
                issued_at=inv.issued_at,
                payment=payment,
                kind=inv.kind,
                raw_totals=inv.totals,
                credit_note_ref=cn_ref,
            )
    branding_cfg = await _read_setting_or_db(db, redis, "branding")
    await _attach_invoice_media_data_uris(
        render_data,
        tpl_def,
        branding_cfg=branding_cfg,
        adapters=adapters,
        settings=settings,
    )
    rendered = render_invoice_pdf(tpl_def, render_data, include_page1_png=False)
    return inv.number, rendered.pdf_bytes


async def get_booking_invoice_pdf_bytes(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    booking_id: uuid.UUID,
    user: User,
    kind: str | None = None,
) -> tuple[str, bytes]:
    """Return frozen or dynamically rendered PDF bytes for a renter or authorised staff."""
    booking, b_user, profile, venue, addons = await repository.load_booking_invoice_context(
        db, booking_id
    )
    if booking is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Booking not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    if booking.user_id != user.id:
        allowed_staff = False
        if user.role_type == UserRoleType.STAFF.value:
            _roles, permissions, assigned_venue_ids = await rbac_service.get_effective_access(
                db, redis, user.id
            )
            if PermissionCode.INVOICES_VIEW.value in permissions and (
                assigned_venue_ids is None or booking.venue_id in assigned_venue_ids
            ):
                allowed_staff = True
        if not allowed_staff:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "You do not have permission to download this booking's invoice.",
                status_code=status.HTTP_403_FORBIDDEN,
            )

    rows = await repository.list_booking_invoices(db, booking_id)
    target_kind = (
        InvoiceKind.CREDIT_NOTE.value if kind == "credit_note" else InvoiceKind.TAX_INVOICE.value
    )
    selected = next((r for r in rows if r.kind == target_kind), None)
    if selected is None and kind is None and rows:
        selected = rows[0]

    if selected is not None:
        return await get_invoice_pdf_bytes(
            db, settings, adapters, invoice_id=selected.id, redis=redis
        )

    if kind == "credit_note":
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Credit note has not been issued for this booking.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    captured_payment = (
        await db.execute(
            select(Payment)
            .where(
                Payment.booking_id == booking.id,
                Payment.status.in_(
                    [
                        PaymentStatus.CAPTURED.value,
                        PaymentStatus.REFUNDED.value,
                        PaymentStatus.PARTIALLY_REFUNDED.value,
                    ]
                ),
            )
            .order_by(Payment.captured_at.desc().nulls_last(), Payment.created_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()
    if captured_payment is not None:
        issued = await issue_for_payment(
            db,
            redis,
            settings,
            adapters,
            booking=booking,
            payment=captured_payment,
        )
        await db.commit()
        return await get_invoice_pdf_bytes(
            db, settings, adapters, invoice_id=issued.id, redis=redis
        )

    if booking.status in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}:
        tpl_row = await ensure_default_invoice_template(db)
        tpl_def = normalize_template_definition(tpl_row.definition)
        snapshot = await _build_fallback_booking_snapshot(
            db,
            settings,
            redis=redis,
            booking=booking,
            user=b_user,
            profile=profile,
            venue=venue,
            addons=addons,
            invoice_id=booking.id,
            invoice_number=booking.reference,
            issued_at=booking.confirmed_at or booking.created_at,
        )
        branding_cfg = await _read_setting_or_db(db, redis, "branding")
        await _attach_invoice_media_data_uris(
            snapshot,
            tpl_def,
            branding_cfg=branding_cfg,
            adapters=adapters,
            settings=settings,
        )
        rendered = render_invoice_pdf(tpl_def, snapshot, include_page1_png=False)
        return booking.reference, rendered.pdf_bytes

    raise AppError(
        ErrorCode.NOT_FOUND,
        "Invoice has not been issued for this booking yet.",
        status_code=status.HTTP_404_NOT_FOUND,
    )


async def verify_invoice_public(
    db: AsyncSession,
    settings: Settings,
    *,
    token: str,
) -> InvoiceVerifyResponse:
    invoice_id = verify_verification_token(settings.secret_key, token)
    if invoice_id is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Invalid or unrecognized invoice verification token.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    inv = await repository.get_invoice_by_id(db, invoice_id)
    if inv is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Invoice record not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    snap = inv.data_snapshot or {}
    inst = snap.get("institution") or {}
    return InvoiceVerifyResponse(
        valid=True,
        number=inv.number,
        kind=inv.kind,
        issued_at=inv.issued_at,
        institution_name=str(inst.get("legal_name") or "SJB Institute of Technology"),
        booking_reference=str(snap.get("booking_reference") or ""),
        totals=dict(inv.totals),
    )


async def list_templates(
    db: AsyncSession, *, key: str | None = None
) -> list[InvoiceTemplateRead]:
    await ensure_default_invoice_template(db)
    await db.commit()
    rows = await repository.list_invoice_templates(db, key=key)
    return [InvoiceTemplateRead.model_validate(r) for r in rows]


async def build_preview_sample_data(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    definition: dict[str, Any],
) -> dict[str, Any]:
    tpl_def = validate_template_definition(definition)
    sample_data = build_sample_invoice_data()
    branding_cfg = await _read_setting_or_db(db, redis, "branding")
    if branding_cfg.get("logo_url"):
        sample_data["institution"]["logo_url"] = branding_cfg.get("logo_url")
    await _attach_invoice_media_data_uris(
        sample_data,
        tpl_def,
        branding_cfg=branding_cfg,
        adapters=adapters,
        settings=settings,
    )
    return sample_data


def preview_template(
    definition: dict[str, Any],
    *,
    include_png: bool = True,
    sample_data: dict[str, Any] | None = None,
) -> InvoiceTemplatePreviewResponse:
    tpl_def: InvoiceTemplateDefinition = validate_template_definition(definition)
    data = sample_data if sample_data is not None else build_sample_invoice_data()
    rendered = render_invoice_pdf(tpl_def, data, include_page1_png=include_png)
    return InvoiceTemplatePreviewResponse(
        page_count=rendered.page_count,
        pdf_base64=base64.b64encode(rendered.pdf_bytes).decode("ascii"),
        png_page1_base64=(
            base64.b64encode(rendered.png_page1_bytes).decode("ascii")
            if rendered.png_page1_bytes
            else None
        ),
    )


def render_preview_raw(
    definition: dict[str, Any],
    *,
    output_format: str,
    sample_data: dict[str, Any] | None = None,
) -> tuple[bytes, str]:
    tpl_def = validate_template_definition(definition)
    data = sample_data if sample_data is not None else build_sample_invoice_data()
    rendered = render_invoice_pdf(
        tpl_def, data, include_page1_png=(output_format == "png")
    )
    if output_format == "png":
        return (rendered.png_page1_bytes or b""), "image/png"
    return rendered.pdf_bytes, "application/pdf"


async def save_template_draft(
    db: AsyncSession,
    *,
    actor: User,
    key: str,
    definition: dict[str, Any],
    ip: str | None = None,
    request_id: str | None = None,
) -> InvoiceTemplateRead:
    await ensure_default_invoice_template(db)
    tpl_def = validate_template_definition(definition)
    next_version = await repository.get_max_template_version(db, key=key) + 1
    row = InvoiceTemplate(
        key=key,
        version=next_version,
        status=VersionedDocStatus.DRAFT.value,
        definition=tpl_def.model_dump(mode="json"),
        created_by=actor.id,
    )
    db.add(row)
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "invoice_template.draft_saved",
        "invoice_template",
        row.id,
        after={"key": key, "version": next_version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(row)
    return InvoiceTemplateRead.model_validate(row)


async def publish_template_version(
    db: AsyncSession,
    *,
    actor: User,
    key: str,
    version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> InvoiceTemplateRead:
    target = await repository.get_template_version(db, key=key, version=version)
    if target is None:
        raise AppError(ErrorCode.NOT_FOUND, "Template version not found.", status_code=404)

    validate_template_definition(target.definition)
    await repository.archive_published_templates(db, key=key)
    target.status = VersionedDocStatus.PUBLISHED.value
    target.published_at = utc_now()
    await audit_service.log(
        db,
        actor,
        "invoice_template.published",
        "invoice_template",
        target.id,
        after={"key": key, "version": version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(target)
    return InvoiceTemplateRead.model_validate(target)


async def restore_template_version(
    db: AsyncSession,
    *,
    actor: User,
    key: str,
    version: int,
    publish: bool = True,
    ip: str | None = None,
    request_id: str | None = None,
) -> InvoiceTemplateRead:
    source = await repository.get_template_version(db, key=key, version=version)
    if source is None:
        raise AppError(ErrorCode.NOT_FOUND, "Template version not found.", status_code=404)

    tpl_def = normalize_template_definition(source.definition)
    next_version = await repository.get_max_template_version(db, key=key) + 1
    if publish:
        await repository.archive_published_templates(db, key=key)

    restored = InvoiceTemplate(
        key=key,
        version=next_version,
        status=(
            VersionedDocStatus.PUBLISHED.value
            if publish
            else VersionedDocStatus.DRAFT.value
        ),
        definition=tpl_def.model_dump(mode="json"),
        created_by=actor.id,
        published_at=utc_now() if publish else None,
    )
    db.add(restored)
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "invoice_template.restored",
        "invoice_template",
        restored.id,
        after={"key": key, "restored_from_version": version, "new_version": next_version},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(restored)
    return InvoiceTemplateRead.model_validate(restored)


def get_sample_data_payload() -> dict[str, Any]:
    return build_sample_invoice_data()
