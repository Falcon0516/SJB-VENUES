"""Tests for invoice template schema, PDF/PNG rendering, concurrency numbering, and lifecycle."""

import asyncio
import base64
import copy
import uuid
from datetime import UTC, datetime, timedelta

import pytest
from httpx import AsyncClient
from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession

from app.core.enums import BookingStatus, ErrorCode, InvoiceKind
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.payments import Invoice, InvoiceCounter, InvoiceTemplate, Payment
from app.core.models.system import AuditLog
from app.modules.invoices.numbering import allocate_invoice_number, format_invoice_number
from app.modules.invoices.renderer import extract_pdf_text, render_invoice_pdf
from app.modules.invoices.template_schema import (
    DEFAULT_INVOICE_TEMPLATE_DICT,
    build_sample_invoice_data,
    get_default_template_definition,
    normalize_template_definition,
    validate_template_definition,
)
from tests.conftest import BookingFactory, VenueFactory
from tests.unit.invoices.conftest import auth_headers_for_user


def test_template_validation_rejects_invalid_and_unsafe_definitions() -> None:
    valid = copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT)
    parsed = validate_template_definition(valid)
    assert parsed.page.size.value == "A4"

    # Unknown section type fails
    bad_type = copy.deepcopy(valid)
    bad_type["sections"].append({"id": "x", "type": "unknown_widget", "enabled": True, "order": 99})
    with pytest.raises(AppError) as exc_info:
        validate_template_definition(bad_type)
    assert exc_info.value.code == ErrorCode.TEMPLATE_INVALID

    # Missing required totals fails
    no_totals = copy.deepcopy(valid)
    no_totals["sections"] = [s for s in no_totals["sections"] if s["type"] != "totals"]
    with pytest.raises(AppError) as exc_info2:
        validate_template_definition(no_totals)
    assert exc_info2.value.code == ErrorCode.TEMPLATE_INVALID

    # XSS / script tag fails
    xss = copy.deepcopy(valid)
    xss["sections"][10]["text"] = "Terms <script>alert(1)</script>"
    with pytest.raises(AppError) as exc_info3:
        validate_template_definition(xss)
    assert exc_info3.value.code == ErrorCode.TEMPLATE_INVALID

    # Invalid font fails
    bad_font = copy.deepcopy(valid)
    bad_font["theme"]["font_family"] = "Comic Sans MS"
    with pytest.raises(AppError) as exc_info4:
        validate_template_definition(bad_font)
    assert exc_info4.value.code == ErrorCode.TEMPLATE_INVALID


def test_legacy_seed_blocks_template_normalizes_cleanly() -> None:
    legacy = {
        "paper_size": "A4",
        "margins_mm": {"top": 14, "right": 14, "bottom": 14, "left": 14},
        "font_family": "Inter",
        "accent_color": "#14233C",
        "watermark_paid": True,
        "blocks": [
            {"key": "institution_header", "label": "SJB Institute of Technology", "enabled": True, "order": 1},
            {"key": "line_items", "label": "Charges", "enabled": True, "order": 5},
            {"key": "totals", "label": "Total Payable", "enabled": True, "order": 8},
        ],
    }
    tpl = normalize_template_definition(legacy)
    assert tpl.theme.accent == "#14233C"
    assert tpl.watermark.enabled is True
    assert any(s.type.value == "line_items" for s in tpl.sections)


def test_pdf_smoke_test_page_count_one_and_text_present() -> None:
    tpl = get_default_template_definition()
    data = build_sample_invoice_data()
    rendered = render_invoice_pdf(tpl, data, include_page1_png=True)

    assert rendered.pdf_bytes.startswith(b"%PDF-")
    assert rendered.page_count == 1
    assert rendered.png_page1_bytes is not None
    assert rendered.png_page1_bytes.startswith(b"\x89PNG")

    text = extract_pdf_text(rendered.pdf_bytes)
    assert "SJB/2026-27/00001" in text
    assert "48,808" in text
    assert "SJB Institute of Technology" in text
    assert "Jai Sri Gurudev" in text
    assert "Sri Adichunchanagiri Shikshana Trust" in text
    assert "#C84A0A" in rendered.html
    assert "heritage-print-strip" in rendered.html


async def test_100_parallel_invoice_numbering_gap_free(db_engine: AsyncEngine) -> None:
    """100 concurrent issuances produce strictly unique, gap-free sequential numbers."""
    fy_pattern = "TESTCONC/{FY}/{SEQ:5}"
    test_dt = datetime(2026, 6, 15, 10, 0, tzinfo=UTC)
    expected_fy = "2026-27"

    # Ensure clean starting counter
    async with db_engine.begin() as conn:
        await conn.execute(
            delete(InvoiceCounter).where(InvoiceCounter.financial_year == expected_fy)
        )

    async def _allocate_one() -> str:
        async with AsyncSession(db_engine, expire_on_commit=False) as sess:
            num, _fy, _seq = await allocate_invoice_number(
                sess,
                kind=InvoiceKind.TAX_INVOICE,
                pattern=fy_pattern,
                fy_start_month=4,
                issued_at=test_dt,
            )
            await sess.commit()
            return num

    try:
        numbers = await asyncio.gather(*[_allocate_one() for _ in range(100)])
        assert len(numbers) == 100
        assert len(set(numbers)) == 100
        expected = [
            format_invoice_number(
                pattern=fy_pattern, seq=i, issued_at=test_dt, fy_start_month=4
            )
            for i in range(1, 101)
        ]
        assert sorted(numbers) == expected
    finally:
        async with db_engine.begin() as conn:
            await conn.execute(
                delete(InvoiceCounter).where(InvoiceCounter.financial_year == expected_fy)
            )


async def test_template_designer_versioning_preview_and_frozen_snapshot_isolation(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    super_admin = (
        await seeded_db.execute(select(User).where(User.email == "super@sjbit.edu.in"))
    ).scalar_one()
    admin_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()
    finance_user = (
        await seeded_db.execute(select(User).where(User.email == "finance@sjbit.edu.in"))
    ).scalar_one()
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()

    super_headers = auth_headers_for_user(super_admin)
    admin_headers = auth_headers_for_user(admin_user)
    finance_headers = auth_headers_for_user(finance_user)
    renter_headers = auth_headers_for_user(renter)

    # Permission check: administration lacks config.tax_invoice
    forbidden = await a04_client.get("/api/v1/admin/invoice-templates", headers=admin_headers)
    assert forbidden.status_code == 403

    # Sample data + live preview (JSON, PDF, PNG)
    sample_resp = await a04_client.get(
        "/api/v1/admin/invoice-templates/sample-data", headers=super_headers
    )
    assert sample_resp.status_code == 200
    assert sample_resp.json()["totals"]["grand_total_paise"] == 4_880_800

    draft_def = copy.deepcopy(DEFAULT_INVOICE_TEMPLATE_DICT)
    draft_def["sections"][1]["label"] = "SJBIT CUSTOM TAX INVOICE V2"
    draft_def["theme"]["accent"] = "#14233C"

    preview_json = await a04_client.post(
        "/api/v1/admin/invoice-templates/preview",
        headers=super_headers,
        json={"definition": draft_def, "include_png": True},
    )
    assert preview_json.status_code == 200
    pdata = preview_json.json()
    assert pdata["page_count"] == 1
    assert base64.b64decode(pdata["pdf_base64"]).startswith(b"%PDF-")
    assert base64.b64decode(pdata["png_page1_base64"]).startswith(b"\x89PNG")

    preview_pdf = await a04_client.post(
        "/api/v1/admin/invoice-templates/preview?format=pdf",
        headers=super_headers,
        json={"definition": draft_def},
    )
    assert preview_pdf.status_code == 200
    assert preview_pdf.headers["content-type"] == "application/pdf"
    assert "SJBIT CUSTOM TAX INVOICE V2" in extract_pdf_text(preview_pdf.content)

    # Save invalid draft returns TEMPLATE_INVALID
    bad_def = copy.deepcopy(draft_def)
    bad_def["sections"] = [s for s in bad_def["sections"] if s["type"] != "line_items"]
    bad_resp = await a04_client.post(
        "/api/v1/admin/invoice-templates",
        headers=super_headers,
        json={"key": "default", "definition": bad_def},
    )
    assert bad_resp.status_code == 422
    assert bad_resp.json()["code"] == ErrorCode.TEMPLATE_INVALID

    # Create venue & two bookings to prove snapshot freeze across template versions
    venue = VenueFactory.build(booking_mode="instant", name="Auditorium Test")
    seeded_db.add(venue)
    await seeded_db.flush()

    b1 = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 200_000, "total_paise": 1_380_000},
        total_paise=1_380_000,
    )
    b2 = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        starts_at=datetime.now(UTC) + timedelta(days=9),
        ends_at=datetime.now(UTC) + timedelta(days=9, hours=4),
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 200_000, "total_paise": 1_380_000},
        total_paise=1_380_000,
    )
    seeded_db.add_all([b1, b2])
    await seeded_db.flush()

    # Pay booking 1 under v1
    ord1 = await a04_client.post(
        "/api/v1/payments/orders",
        headers=renter_headers,
        json={"booking_id": str(b1.id)},
    )
    assert ord1.status_code == 200
    oid1 = ord1.json()["checkout"]["order_id"]
    comp1 = await a04_client.post(
        f"/api/v1/dev/mock-checkout/{oid1}/complete",
        json={"action": "upi_success"},
    )
    assert comp1.status_code == 200

    # Save and publish v2
    save_v2 = await a04_client.post(
        "/api/v1/admin/invoice-templates",
        headers=super_headers,
        json={"key": "default", "definition": draft_def},
    )
    assert save_v2.status_code == 200
    v2_num = save_v2.json()["version"]
    pub_v2 = await a04_client.post(
        f"/api/v1/admin/invoice-templates/default/versions/{v2_num}/publish",
        headers=super_headers,
    )
    assert pub_v2.status_code == 200
    assert pub_v2.json()["status"] == "published"

    # Pay booking 2 under v2
    ord2 = await a04_client.post(
        "/api/v1/payments/orders",
        headers=renter_headers,
        json={"booking_id": str(b2.id)},
    )
    assert ord2.status_code == 200
    oid2 = ord2.json()["checkout"]["order_id"]
    comp2 = await a04_client.post(
        f"/api/v1/dev/mock-checkout/{oid2}/complete",
        json={"action": "card_success"},
    )
    assert comp2.status_code == 200

    inv1_bundle = await a04_client.get(
        f"/api/v1/bookings/{b1.id}/invoice", headers=renter_headers
    )
    inv2_bundle = await a04_client.get(
        f"/api/v1/bookings/{b2.id}/invoice", headers=renter_headers
    )
    assert inv1_bundle.status_code == 200
    assert inv2_bundle.status_code == 200
    inv1 = inv1_bundle.json()["invoice"]
    inv2 = inv2_bundle.json()["invoice"]
    assert inv1["template_version"] == 1
    assert inv2["template_version"] == v2_num

    # Download PDFs as finance and verify frozen content
    pdf1 = await a04_client.get(
        f"/api/v1/staff/invoices/{inv1['id']}/pdf", headers=finance_headers
    )
    pdf2 = await a04_client.get(
        f"/api/v1/staff/invoices/{inv2['id']}/pdf", headers=finance_headers
    )
    assert pdf1.status_code == 200 and pdf2.status_code == 200
    txt1 = extract_pdf_text(pdf1.content)
    txt2 = extract_pdf_text(pdf2.content)
    assert "SJBIT CUSTOM TAX INVOICE V2" not in txt1
    assert "SJBIT CUSTOM TAX INVOICE V2" in txt2

    # Public QR verification hides PII and reports valid totals
    verify_url = inv2["verification_url"]
    verify_path = "/api/v1" + verify_url.split("/api/v1", 1)[1]
    verify_resp = await a04_client.get(verify_path)
    assert verify_resp.status_code == 200
    vjson = verify_resp.json()
    assert vjson["valid"] is True
    assert vjson["number"] == inv2["number"]
    assert "email" not in vjson

    bad_verify = await a04_client.get(f"/api/v1/invoices/verify/{uuid.uuid4().hex}.bad")
    assert bad_verify.status_code == 404

    # Reissue invoice with GSTIN correction
    reissue = await a04_client.post(
        f"/api/v1/staff/invoices/{inv1['id']}/reissue",
        headers=finance_headers,
        json={
            "reason": "Update customer billing GSTIN per accounts verification",
            "bill_to_override": {
                "gstin": "27AAPFU0939F1ZV",
                "state_code": "27",
                "state_name": "Maharashtra",
            },
        },
    )
    assert reissue.status_code == 200
    reissued_data = reissue.json()
    assert reissued_data["number"] != inv1["number"]
    assert reissued_data["data_snapshot"]["reissued_from"]["original_invoice_number"] == inv1["number"]
    assert reissued_data["totals"]["igst_total_paise"] > 0

    # Restore v1 creates v3 published
    restore_resp = await a04_client.post(
        "/api/v1/admin/invoice-templates/default/restore/1",
        headers=super_headers,
    )
    assert restore_resp.status_code == 200
    assert restore_resp.json()["version"] == v2_num + 1
    assert restore_resp.json()["status"] == "published"

    # List staff invoices
    staff_list = await a04_client.get("/api/v1/staff/invoices", headers=finance_headers)
    assert staff_list.status_code == 200
    assert len(staff_list.json()["items"]) >= 3

    # Audit log checks
    audits = (
        await seeded_db.execute(select(AuditLog.action).where(AuditLog.entity.in_(["invoice", "invoice_template"])))
    ).scalars().all()
    assert "invoice.issued" in audits
    assert "invoice.reissued" in audits
    assert "invoice_template.published" in audits
    assert "invoice_template.restored" in audits
    _ = (fake_adapters, Invoice, InvoiceTemplate, Payment)
