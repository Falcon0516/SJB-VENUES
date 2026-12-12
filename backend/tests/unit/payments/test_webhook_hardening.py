"""Hardening tests for Razorpay webhook verification, mismatch guards, SSE events, and balance capture."""

import json
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import pytest
from httpx import AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.enums import BookingEventType, BookingStatus, PaymentStatus
from app.core.events import DomainEvent, event_bus
from app.core.models.bookings import Booking, BookingEvent
from app.core.models.payments import Invoice, Payment
from app.core.models.system import AuditLog
from tests.conftest import BookingFactory, FakeAdapterBundle


async def _seed_booking_payment(
    db: AsyncSession,
    *,
    create_user_in_db: Any,
    create_venue_in_db: Any,
    booking_status: str = BookingStatus.PAYMENT_PENDING.value,
    payment_status: str = PaymentStatus.CREATED.value,
    amount_paise: int = 500_000,
    razorpay_payment_id: str | None = None,
) -> tuple[Booking, Payment]:
    user = await create_user_in_db()
    venue = await create_venue_in_db()
    starts = datetime.now(UTC).replace(minute=0, second=0, microsecond=0) + timedelta(days=5)
    booking = BookingFactory.build(
        user_id=user.id,
        venue_id=venue.id,
        reference=f"SJB-2026-{uuid.uuid4().hex[:6].upper()}",
        status=booking_status,
        starts_at=starts,
        ends_at=starts + timedelta(hours=3),
        total_paise=amount_paise,
        price_snapshot={
            "taxable_subtotal_paise": 400_000,
            "gst_paise": 72_000,
            "deposit_paise": 28_000,
            "total_paise": amount_paise,
        },
    )
    db.add(booking)
    await db.flush()

    payment = Payment(
        booking_id=booking.id,
        provider="razorpay",
        razorpay_order_id=f"order_wh_{uuid.uuid4().hex[:10]}",
        razorpay_payment_id=razorpay_payment_id,
        amount_paise=amount_paise,
        currency="INR",
        status=payment_status,
        receipt=booking.reference,
    )
    db.add(payment)
    await db.commit()
    await db.refresh(booking)
    await db.refresh(payment)
    return booking, payment


async def test_webhook_rejects_amount_and_currency_mismatch_without_confirming(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
    test_settings: Settings,
) -> None:
    booking, payment = await _seed_booking_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
        amount_paise=500_000,
    )

    # 1) Amount mismatch
    body_bad_amt = json.dumps(
        {
            "event": "payment.captured",
            "payload": {
                "payment": {
                    "entity": {
                        "id": "pay_bad_amt_1",
                        "order_id": payment.razorpay_order_id,
                        "amount": 10_000,
                        "currency": "INR",
                        "status": "captured",
                        "method": "upi",
                    }
                }
            },
        }
    ).encode("utf-8")
    resp = await a04_client.post(
        f"{test_settings.api_prefix}/webhooks/razorpay",
        content=body_bad_amt,
        headers={
            "X-Razorpay-Signature": fake_adapters.payment.sign_webhook(body_bad_amt),
            "X-Razorpay-Event-Id": f"evt_bad_amt_{uuid.uuid4().hex[:6]}",
        },
    )
    assert resp.status_code == 200
    assert resp.json()["status"] == "mismatch"

    # 2) Currency mismatch
    body_bad_ccy = json.dumps(
        {
            "event": "payment.captured",
            "payload": {
                "payment": {
                    "entity": {
                        "id": "pay_bad_ccy_1",
                        "order_id": payment.razorpay_order_id,
                        "amount": 500_000,
                        "currency": "USD",
                        "status": "captured",
                        "method": "card",
                    }
                }
            },
        }
    ).encode("utf-8")
    resp2 = await a04_client.post(
        f"{test_settings.api_prefix}/webhooks/razorpay",
        content=body_bad_ccy,
        headers={
            "X-Razorpay-Signature": fake_adapters.payment.sign_webhook(body_bad_ccy),
            "X-Razorpay-Event-Id": f"evt_bad_ccy_{uuid.uuid4().hex[:6]}",
        },
    )
    assert resp2.status_code == 200
    assert resp2.json()["status"] == "mismatch"

    await seeded_db.refresh(booking)
    await seeded_db.refresh(payment)
    assert payment.status == PaymentStatus.CREATED.value
    assert booking.status == BookingStatus.PAYMENT_PENDING.value

    audits = (
        await seeded_db.execute(
            select(AuditLog).where(
                AuditLog.entity_id == str(payment.id),
                AuditLog.action == "payment.amount_mismatch",
            )
        )
    ).scalars().all()
    assert len(audits) == 2


async def test_order_paid_preserves_existing_payment_id_and_publishes_capture_sse(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
    test_settings: Settings,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    booking, payment = await _seed_booking_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
        payment_status=PaymentStatus.AUTHORIZED.value,
        razorpay_payment_id="pay_existing_auth_77",
    )

    published: list[DomainEvent] = []
    orig_publish = event_bus.publish

    async def _capture_publish(event: DomainEvent) -> None:
        published.append(event)
        await orig_publish(event)

    monkeypatch.setattr(event_bus, "publish", _capture_publish)

    long_event_id = "evt_" + ("x" * 310)
    body = json.dumps(
        {
            "event": "order.paid",
            "payload": {
                "order": {
                    "entity": {
                        "id": payment.razorpay_order_id,
                        "amount": 500_000,
                        "amount_paid": 500_000,
                        "currency": "INR",
                        "status": "paid",
                    }
                }
            },
        }
    ).encode("utf-8")
    sig = fake_adapters.payment.sign_webhook(body)
    resp = await a04_client.post(
        f"{test_settings.api_prefix}/webhooks/razorpay",
        content=body,
        headers={"X-Razorpay-Signature": sig, "X-Razorpay-Event-Id": long_event_id},
    )
    assert resp.status_code == 200
    assert resp.json()["payment_status"] == PaymentStatus.CAPTURED.value
    assert resp.json()["booking_status"] == BookingStatus.CONFIRMED.value

    await seeded_db.refresh(payment)
    assert payment.razorpay_payment_id == "pay_existing_auth_77"

    event_names = [e.name for e in published]
    assert "booking.confirmed" in event_names
    assert "payment.captured" in event_names
    cap_evt = next(e for e in published if e.name == "payment.captured")
    assert cap_evt.publish_realtime is True
    assert cap_evt.payload["venue_id"] == str(booking.venue_id)
    assert cap_evt.payload["booking_id"] == str(booking.id)
    assert cap_evt.payload["razorpay_payment_id"] == "pay_existing_auth_77"

    # Re-deliver same oversized event ID -> cleanly deduplicated without DB key truncation crash
    dup = await a04_client.post(
        f"{test_settings.api_prefix}/webhooks/razorpay",
        content=body,
        headers={"X-Razorpay-Signature": sig, "X-Razorpay-Event-Id": long_event_id},
    )
    assert dup.status_code == 200
    assert dup.json()["status"] == "duplicate"


async def test_already_confirmed_booking_captures_balance_payment_without_late_terminal_log(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    redis_client: Redis,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
    test_settings: Settings,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    _ = redis_client
    booking, payment = await _seed_booking_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
        booking_status=BookingStatus.CONFIRMED.value,
        amount_paise=125_000,
    )

    published: list[DomainEvent] = []
    orig_publish = event_bus.publish

    async def _capture_publish(event: DomainEvent) -> None:
        published.append(event)
        await orig_publish(event)

    monkeypatch.setattr(event_bus, "publish", _capture_publish)

    body = json.dumps(
        {
            "event": "payment.captured",
            "payload": {
                "payment": {
                    "entity": {
                        "id": "pay_balance_99",
                        "order_id": payment.razorpay_order_id,
                        "amount": 125_000,
                        "currency": "INR",
                        "status": "captured",
                        "method": "netbanking",
                    }
                }
            },
        }
    ).encode("utf-8")
    resp = await a04_client.post(
        f"{test_settings.api_prefix}/webhooks/razorpay",
        content=body,
        headers={
            "X-Razorpay-Signature": fake_adapters.payment.sign_webhook(body),
            "X-Razorpay-Event-Id": f"evt_bal_{uuid.uuid4().hex[:6]}",
        },
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["payment_status"] == PaymentStatus.CAPTURED.value
    assert data["booking_status"] == BookingStatus.CONFIRMED.value
    assert data["invoice_number"]

    await seeded_db.refresh(payment)
    assert payment.status == PaymentStatus.CAPTURED.value

    late_audits = (
        await seeded_db.execute(
            select(AuditLog).where(
                AuditLog.entity_id == str(payment.id),
                AuditLog.action == "payment.captured_late_terminal",
            )
        )
    ).scalars().all()
    assert late_audits == []

    inv = (
        await seeded_db.execute(select(Invoice).where(Invoice.payment_id == payment.id))
    ).scalar_one_or_none()
    assert inv is not None

    bk_events = (
        await seeded_db.execute(
            select(BookingEvent).where(
                BookingEvent.booking_id == booking.id,
                BookingEvent.type == BookingEventType.PAYMENT_CAPTURED.value,
            )
        )
    ).scalars().all()
    assert len(bk_events) == 1
    assert any(e.name == "payment.captured" for e in published)
