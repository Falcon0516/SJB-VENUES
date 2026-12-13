"""Tests for payment order creation, mock checkout, Razorpay webhooks, idempotency, and reconciliation."""

import json
from datetime import UTC, datetime, timedelta

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.payment_provider import MockPaymentProvider
from app.core.enums import BookingStatus, DepositStatus, ErrorCode, PaymentStatus
from app.core.models.auth import User
from app.core.models.bookings import BookingAddon, BookingEvent
from app.core.models.payments import Deposit, Invoice, Payment
from app.core.models.venues import Addon
from app.core.time import to_ist
from tests.conftest import BookingFactory, VenueFactory
from tests.unit.payments.conftest import auth_headers_for_user


async def test_mock_provider_full_checkout_webhook_invoice_and_email(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    finance = (
        await seeded_db.execute(select(User).where(User.email == "finance@sjbit.edu.in"))
    ).scalar_one()
    r_headers = auth_headers_for_user(renter)
    f_headers = auth_headers_for_user(finance)

    venue = VenueFactory.build(name="Main Auditorium", booking_mode="request")
    addon = Addon(
        slug="extra-chairs-test",
        name="Extra Chairs",
        unit="piece",
        price_paise=2_500,
        min_qty=1,
        max_qty=200,
        stock=100,
    )
    seeded_db.add_all([venue, addon])
    await seeded_db.flush()

    booking = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        status=BookingStatus.APPROVED.value,
        payment_deadline=datetime.now(UTC) + timedelta(hours=24),
        price_snapshot={
            "rental_paise": 3_450_000,
            "addons_paise": 62_500,
            "cleaning_paise": 200_000,
            "tax_paise": 668_250,
            "deposit_paise": 500_000,
            "total_paise": 4_880_800,
        },
        total_paise=4_880_800,
    )
    seeded_db.add(booking)
    await seeded_db.flush()

    seeded_db.add(
        BookingAddon(
            booking_id=booking.id,
            addon_id=addon.id,
            addon_name_snapshot="Extra Chairs",
            unit="piece",
            qty=25,
            unit_price_paise=2_500,
            total_paise=62_500,
        )
    )
    await seeded_db.flush()

    # 1. Create order with Idempotency-Key + verify replay & conflict
    idem_headers = {**r_headers, "Idempotency-Key": "pay-order-idem-1"}
    order_resp = await a04_client.post(
        "/api/v1/payments/orders",
        headers=idem_headers,
        json={"booking_id": str(booking.id)},
    )
    assert order_resp.status_code == 200
    order_data = order_resp.json()
    order_id = order_data["checkout"]["order_id"]
    assert order_data["checkout"]["amount_paise"] == 4_880_800
    assert f"/dev/mock-checkout/{order_id}" in order_data["checkout"]["checkout_url"]

    replay = await a04_client.post(
        "/api/v1/payments/orders",
        headers=idem_headers,
        json={"booking_id": str(booking.id)},
    )
    assert replay.status_code == 200
    assert replay.json()["payment_id"] == order_data["payment_id"]

    conflict = await a04_client.post(
        "/api/v1/payments/orders",
        headers=idem_headers,
        json={"booking_id": "00000000-0000-0000-0000-000000000001"},
    )
    assert conflict.status_code == 409
    assert conflict.json()["code"] == ErrorCode.IDEMPOTENCY_CONFLICT

    # 2. Verify client callback does NOT mark booking confirmed before webhook
    pay_sig = fake_adapters.payment.sign_payment(order_id, "pay_mock_client_1")
    bad_sig_resp = await a04_client.post(
        "/api/v1/payments/verify",
        headers=r_headers,
        json={
            "razorpay_order_id": order_id,
            "razorpay_payment_id": "pay_mock_client_1",
            "razorpay_signature": "tampered",
        },
    )
    assert bad_sig_resp.status_code == 400
    assert bad_sig_resp.json()["code"] == ErrorCode.PAYMENT_SIGNATURE_INVALID

    verify_resp = await a04_client.post(
        "/api/v1/payments/verify",
        headers=r_headers,
        json={
            "razorpay_order_id": order_id,
            "razorpay_payment_id": "pay_mock_client_1",
            "razorpay_signature": pay_sig,
        },
    )
    assert verify_resp.status_code == 200
    assert verify_resp.json()["status"] == "processing"
    await seeded_db.refresh(booking)
    assert booking.status == BookingStatus.APPROVED.value

    # 3. Branded mock checkout page HTML
    html_resp = await a04_client.get(f"/api/v1/dev/mock-checkout/{order_id}")
    assert html_resp.status_code == 200
    assert "Pay with UPI (success)" in html_resp.text
    assert "Pay with card (success)" in html_resp.text
    assert "Simulate failure" in html_resp.text
    assert "Simulate pending then success" in html_resp.text
    assert "#0F2238" in html_resp.text
    assert "#B08D57" in html_resp.text

    # 4. Complete mock checkout -> signs and delivers authentic webhook
    complete_resp = await a04_client.post(
        f"/api/v1/dev/mock-checkout/{order_id}/complete",
        json={"action": "upi_success"},
    )
    assert complete_resp.status_code == 200
    assert complete_resp.json()["payment_status"] == PaymentStatus.CAPTURED.value
    assert complete_resp.json()["booking_status"] == BookingStatus.CONFIRMED.value

    await seeded_db.refresh(booking)
    await seeded_db.refresh(addon)
    assert booking.status == BookingStatus.CONFIRMED.value
    assert booking.event_details.get("pass_token", "").startswith("SJB-PASS:")
    assert booking.event_details.get("stock_committed") is True
    assert addon.stock == 75  # 100 - 25 committed

    deposit = (
        await seeded_db.execute(select(Deposit).where(Deposit.booking_id == booking.id))
    ).scalar_one()
    assert deposit.status == DepositStatus.HELD.value
    assert deposit.amount_paise == 500_000

    invoice = (
        await seeded_db.execute(select(Invoice).where(Invoice.booking_id == booking.id))
    ).scalar_one()
    assert invoice.pdf_key is not None
    assert (fake_adapters.storage.settings if hasattr(fake_adapters.storage, "settings") else True)
    assert ("private-docs", invoice.pdf_key) in fake_adapters.storage.objects

    # Verify emails (payment_received + invoice_ready with PDF attachment)
    assert len(fake_adapters.email.sent) >= 2
    invoice_emails = [
        m for m in fake_adapters.email.sent if m["attachments"]
    ]
    assert len(invoice_emails) == 1
    att_name, att_bytes, att_mime = invoice_emails[0]["attachments"][0]
    assert att_mime == "application/pdf"
    assert att_bytes.startswith(b"%PDF-")

    # 5. History, detail, staff list, and reconciliation
    me_hist = await a04_client.get("/api/v1/me/payments", headers=r_headers)
    assert me_hist.status_code == 200
    assert me_hist.json()["items"][0]["deposit_status"] == DepositStatus.HELD.value

    pay_detail = await a04_client.get(
        f"/api/v1/payments/{order_data['payment_id']}", headers=r_headers
    )
    assert pay_detail.status_code == 200
    assert pay_detail.json()["status"] == PaymentStatus.CAPTURED.value

    staff_list = await a04_client.get("/api/v1/staff/payments", headers=f_headers)
    assert staff_list.status_code == 200
    assert len(staff_list.json()["items"]) >= 1

    today_ist = to_ist(datetime.now(UTC)).date().isoformat()
    recon = await a04_client.get(
        f"/api/v1/staff/payments/reconciliation?date={today_ist}", headers=f_headers
    )
    assert recon.status_code == 200
    assert recon.json()["matched_count"] >= 1
    assert recon.json()["mismatch_count"] == 0


async def test_recorded_razorpay_webhook_fixtures_idempotency_and_out_of_order(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.person@example.com"))
    ).scalar_one()
    r_headers = auth_headers_for_user(renter)

    venue = VenueFactory.build(name="Department Seminar Hall", booking_mode="instant")
    seeded_db.add(venue)
    await seeded_db.flush()

    booking = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        status=BookingStatus.PAYMENT_PENDING.value,
        hold_expires_at=datetime.now(UTC) + timedelta(minutes=15),
        price_snapshot={"rental_paise": 500_000, "deposit_paise": 200_000, "total_paise": 790_000},
        total_paise=790_000,
    )
    seeded_db.add(booking)
    await seeded_db.flush()

    order_resp = await a04_client.post(
        "/api/v1/payments/orders",
        headers=r_headers,
        json={"booking_id": str(booking.id)},
    )
    assert order_resp.status_code == 200
    order_id = order_resp.json()["checkout"]["order_id"]

    provider: MockPaymentProvider = fake_adapters.payment

    # Invalid HMAC signature returns 400 PAYMENT_SIGNATURE_INVALID
    bad_wh = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=b'{"event":"payment.captured"}',
        headers={"X-Razorpay-Signature": "bad_hmac"},
    )
    assert bad_wh.status_code == 400
    assert bad_wh.json()["code"] == ErrorCode.PAYMENT_SIGNATURE_INVALID

    # Recorded Razorpay payment.captured fixture
    captured_payload = {
        "entity": "event",
        "account_id": "acc_RZP123456",
        "event": "payment.captured",
        "contains": ["payment"],
        "payload": {
            "payment": {
                "entity": {
                    "id": "pay_RZP_fixture_001",
                    "entity": "payment",
                    "amount": 790_000,
                    "currency": "INR",
                    "status": "captured",
                    "order_id": order_id,
                    "method": "netbanking",
                    "captured": True,
                }
            }
        },
        "created_at": 1796880000,
    }
    raw_cap = json.dumps(captured_payload, separators=(",", ":")).encode("utf-8")
    sig_cap = provider.sign_webhook(raw_cap)

    wh1 = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=raw_cap,
        headers={
            "X-Razorpay-Signature": sig_cap,
            "X-Razorpay-Event-Id": "evt_rzp_001",
        },
    )
    assert wh1.status_code == 200
    assert wh1.json()["processed"] is True
    assert wh1.json()["booking_status"] == BookingStatus.CONFIRMED.value

    # Replay same event ID -> idempotent duplicate
    wh_dup = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=raw_cap,
        headers={
            "X-Razorpay-Signature": sig_cap,
            "X-Razorpay-Event-Id": "evt_rzp_001",
        },
    )
    assert wh_dup.status_code == 200
    assert wh_dup.json()["status"] == "duplicate"
    assert wh_dup.json()["processed"] is False

    # Secondary order.paid arriving after payment.captured -> idempotent
    order_paid_payload = {
        "entity": "event",
        "event": "order.paid",
        "payload": {
            "order": {
                "entity": {"id": order_id, "entity": "order", "amount_paid": 790_000, "status": "paid"}
            }
        },
        "created_at": 1796880002,
    }
    raw_op = json.dumps(order_paid_payload).encode("utf-8")
    wh_op = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=raw_op,
        headers={
            "X-Razorpay-Signature": provider.sign_webhook(raw_op),
            "X-Razorpay-Event-Id": "evt_rzp_002",
        },
    )
    assert wh_op.status_code == 200
    assert wh_op.json()["status"] == "already_captured"

    # Out-of-order payment.failed arriving AFTER payment.captured MUST NOT downgrade payment or booking
    failed_payload = {
        "entity": "event",
        "event": "payment.failed",
        "payload": {
            "payment": {
                "entity": {
                    "id": "pay_RZP_fixture_001",
                    "order_id": order_id,
                    "status": "failed",
                    "error_description": "Delayed failure event",
                }
            }
        },
        "created_at": 1796880005,
    }
    raw_fail = json.dumps(failed_payload).encode("utf-8")
    wh_fail = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=raw_fail,
        headers={
            "X-Razorpay-Signature": provider.sign_webhook(raw_fail),
            "X-Razorpay-Event-Id": "evt_rzp_003",
        },
    )
    assert wh_fail.status_code == 200
    assert wh_fail.json()["status"] == "ignored_out_of_order"

    await seeded_db.refresh(booking)
    assert booking.status == BookingStatus.CONFIRMED.value
    payment = (
        await seeded_db.execute(select(Payment).where(Payment.razorpay_order_id == order_id))
    ).scalar_one()
    assert payment.status == PaymentStatus.CAPTURED.value


async def test_mock_checkout_failure_and_pending_then_success_and_guards(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    r_headers = auth_headers_for_user(renter)

    venue = VenueFactory.build(name="Board Room", booking_mode="instant")
    seeded_db.add(venue)
    await seeded_db.flush()

    # Unacknowledged conditions guard
    cond_booking = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        status=BookingStatus.APPROVED.value,
        conditions=["No external catering allowed"],
        conditions_acknowledged_at=None,
        payment_deadline=datetime.now(UTC) + timedelta(hours=12),
    )
    seeded_db.add(cond_booking)
    await seeded_db.flush()

    blocked = await a04_client.post(
        "/api/v1/payments/orders",
        headers=r_headers,
        json={"booking_id": str(cond_booking.id)},
    )
    assert blocked.status_code == 409
    assert blocked.json()["code"] == ErrorCode.INVALID_TRANSITION

    # Failure followed by pending_then_success on valid booking
    b = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        starts_at=datetime.now(UTC) + timedelta(days=11),
        ends_at=datetime.now(UTC) + timedelta(days=11, hours=2),
        status=BookingStatus.PAYMENT_PENDING.value,
        hold_expires_at=datetime.now(UTC) + timedelta(minutes=15),
        price_snapshot={"rental_paise": 300_000, "deposit_paise": 0, "total_paise": 354_000},
        total_paise=354_000,
    )
    seeded_db.add(b)
    await seeded_db.flush()

    o1 = (
        await a04_client.post(
            "/api/v1/payments/orders", headers=r_headers, json={"booking_id": str(b.id)}
        )
    ).json()["checkout"]["order_id"]
    fail_res = await a04_client.post(
        f"/api/v1/dev/mock-checkout/{o1}/complete", json={"action": "failure"}
    )
    assert fail_res.status_code == 200
    assert fail_res.json()["payment_status"] == PaymentStatus.FAILED.value
    assert fail_res.json()["booking_status"] == BookingStatus.PAYMENT_PENDING.value

    # Retry new order with pending_then_success
    o2 = (
        await a04_client.post(
            "/api/v1/payments/orders", headers=r_headers, json={"booking_id": str(b.id)}
        )
    ).json()["checkout"]["order_id"]
    pend_res = await a04_client.post(
        f"/api/v1/dev/mock-checkout/{o2}/complete", json={"action": "pending_then_success"}
    )
    assert pend_res.status_code == 200
    assert pend_res.json()["payment_status"] == PaymentStatus.CAPTURED.value
    assert pend_res.json()["booking_status"] == BookingStatus.CONFIRMED.value

    events = (
        await seeded_db.execute(
            select(BookingEvent.type).where(BookingEvent.booking_id == b.id)
        )
    ).scalars().all()
    assert "payment_failed" in events
    assert "payment_captured" in events
