"""Tests for partial refunds, cancellation tiers, deposit release with deductions, and RBAC."""

import json
from datetime import UTC, datetime, timedelta

from httpx import AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.payment_provider import MockPaymentProvider
from app.core.config import Settings
from app.core.enums import (
    BookingStatus,
    DepositStatus,
    ErrorCode,
    InvoiceKind,
    PaymentStatus,
    RefundStatus,
    StaffRoleName,
    UserRoleType,
)
from app.core.models.auth import User
from app.core.models.bookings import BookingEvent
from app.core.models.payments import Deposit, Invoice, Payment, Refund
from app.core.models.rbac import StaffRole, UserRole
from app.core.models.system import AuditLog
from app.core.security import hash_password
from app.modules.payments.refunds import RefundService, compute_cancellation_refund
from tests.conftest import BookingFactory, VenueFactory
from tests.unit.payments.conftest import auth_headers_for_user


def test_cancellation_refund_tier_arithmetic() -> None:
    cfg = {
        "tiers": [
            {"min_hours_before": 168, "refund_percent": 100},
            {"min_hours_before": 48, "refund_percent": 50},
            {"min_hours_before": 0, "refund_percent": 0},
        ],
        "applies_to": ["rental", "addons", "cleaning"],
        "non_refundable_fees_paise": 0,
        "staff_initiated_refund_percent": 100,
        "institute_priority_refund_percent": 100,
    }
    snap = {
        "rental_paise": 4_000_000,
        "addons_paise": 0,
        "cleaning_paise": 0,
        "tax_paise": 0,
        "deposit_paise": 500_000,
    }
    now = datetime(2026, 12, 10, 6, 0, tzinfo=UTC)

    # 5 days before (120 hours) -> 50% of 40,000 = 20,000 + full 5,000 deposit = 25,000
    five_days = compute_cancellation_refund(
        cancellation_config=cfg,
        price_snapshot=snap,
        starts_at=now + timedelta(days=5),
        cancelled_at=now,
    )
    assert five_days.refund_percent == 50
    assert five_days.base_refund_paise == 2_000_000
    assert five_days.deposit_refund_paise == 500_000
    assert five_days.total_refund_paise == 2_500_000

    # 8 days before -> 100%
    eight_days = compute_cancellation_refund(
        cancellation_config=cfg,
        price_snapshot=snap,
        starts_at=now + timedelta(days=8),
        cancelled_at=now,
    )
    assert eight_days.refund_percent == 100
    assert eight_days.total_refund_paise == 4_500_000

    # 12 hours before -> 0% fee refund, deposit refunded
    twelve_hours = compute_cancellation_refund(
        cancellation_config=cfg,
        price_snapshot=snap,
        starts_at=now + timedelta(hours=12),
        cancelled_at=now,
    )
    assert twelve_hours.refund_percent == 0
    assert twelve_hours.base_refund_paise == 0
    assert twelve_hours.deposit_refund_paise == 500_000

    # Staff initiated -> 100% regardless of time
    staff_cancel = compute_cancellation_refund(
        cancellation_config=cfg,
        price_snapshot=snap,
        starts_at=now + timedelta(hours=2),
        cancelled_at=now,
        staff_initiated=True,
    )
    assert staff_cancel.refund_percent == 100
    assert staff_cancel.total_refund_paise == 4_500_000


async def test_manual_partial_refunds_credit_notes_and_permissions(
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
    principal_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()

    coord = User(
        name="Refunds Test Coordinator",
        email="coord.refunds@sjbit.edu.in",
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("Coord@2026!"),
        is_verified=True,
    )
    seeded_db.add(coord)
    await seeded_db.flush()
    coord_role = (
        await seeded_db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    seeded_db.add(UserRole(user_id=coord.id, role_id=coord_role.id))
    await seeded_db.flush()

    r_headers = auth_headers_for_user(renter)
    f_headers = auth_headers_for_user(finance)
    c_headers = auth_headers_for_user(coord)

    venue = VenueFactory.build(name="SJBIT Gallery", booking_mode="instant")
    seeded_db.add(venue)
    await seeded_db.flush()

    booking = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 200_000, "total_paise": 1_380_000},
        total_paise=1_380_000,
    )
    seeded_db.add(booking)
    await seeded_db.flush()

    order_id = (
        await a04_client.post(
            "/api/v1/payments/orders", headers=r_headers, json={"booking_id": str(booking.id)}
        )
    ).json()["checkout"]["order_id"]
    await a04_client.post(
        f"/api/v1/dev/mock-checkout/{order_id}/complete", json={"action": "upi_success"}
    )

    payment = (
        await seeded_db.execute(select(Payment).where(Payment.booking_id == booking.id))
    ).scalar_one()

    # Permission checks: renter & venue_coordinator cannot issue refunds
    for bad_headers in (r_headers, c_headers):
        deny = await a04_client.post(
            f"/api/v1/staff/payments/{payment.id}/refund",
            headers=bad_headers,
            json={"amount_paise": 100_000, "reason": "Test forbidden"},
        )
        assert deny.status_code == 403

    # First partial refund (500_000 paise)
    ref1 = await a04_client.post(
        f"/api/v1/staff/payments/{payment.id}/refund",
        headers=f_headers,
        json={"amount_paise": 500_000, "reason": "Partial cancellation adjustment"},
    )
    assert ref1.status_code == 200
    assert ref1.json()["status"] == RefundStatus.PROCESSED.value

    await seeded_db.refresh(payment)
    assert payment.status == PaymentStatus.PARTIALLY_REFUNDED.value

    # Over-refund beyond remaining 880_000 fails with REFUND_NOT_ALLOWED
    too_much = await a04_client.post(
        f"/api/v1/staff/payments/{payment.id}/refund",
        headers=f_headers,
        json={"amount_paise": 900_000, "reason": "Exceeds remaining balance"},
    )
    assert too_much.status_code == 409
    assert too_much.json()["code"] == ErrorCode.REFUND_NOT_ALLOWED

    # Second refund for exact remaining 880_000 -> Payment status REFUNDED
    ref2 = await a04_client.post(
        f"/api/v1/staff/payments/{payment.id}/refund",
        headers=f_headers,
        json={"amount_paise": 880_000, "reason": "Full remaining settlement"},
    )
    assert ref2.status_code == 200

    await seeded_db.refresh(payment)
    assert payment.status == PaymentStatus.REFUNDED.value

    # Credit notes generated for both refunds
    cns = (
        await seeded_db.execute(
            select(Invoice).where(
                Invoice.booking_id == booking.id,
                Invoice.kind == InvoiceKind.CREDIT_NOTE.value,
            )
        )
    ).scalars().all()
    assert len(cns) == 2
    assert all(cn.number.startswith("SJB/CN/") for cn in cns)

    # Audit log & booking timeline
    ev_types = (
        await seeded_db.execute(
            select(BookingEvent.type).where(BookingEvent.booking_id == booking.id)
        )
    ).scalars().all()
    assert "refund_issued" in ev_types

    audits = (
        await seeded_db.execute(select(AuditLog.action).where(AuditLog.entity == "refund"))
    ).scalars().all()
    assert "payment.refund_issued" in audits
    _ = fake_adapters


async def test_deposit_due_release_with_deductions_and_forfeit(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.person@example.com"))
    ).scalar_one()
    finance = (
        await seeded_db.execute(select(User).where(User.email == "finance@sjbit.edu.in"))
    ).scalar_one()
    principal_user = (
        await seeded_db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()

    coord = User(
        name="Deposits Test Coordinator",
        email="coord.deposits@sjbit.edu.in",
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("Coord@2026!"),
        is_verified=True,
    )
    seeded_db.add(coord)
    await seeded_db.flush()
    coord_role = (
        await seeded_db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    seeded_db.add(UserRole(user_id=coord.id, role_id=coord_role.id))
    await seeded_db.flush()

    r_headers = auth_headers_for_user(renter)
    f_headers = auth_headers_for_user(finance)
    c_headers = auth_headers_for_user(coord)

    venue = VenueFactory.build(name="Indoor Stadium", booking_mode="instant")
    seeded_db.add(venue)
    await seeded_db.flush()

    # Past event ended 100 hours ago -> eligible for deposit release (>72h)
    past_start = datetime.now(UTC) - timedelta(hours=105)
    past_end = datetime.now(UTC) - timedelta(hours=100)
    b1 = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        starts_at=past_start,
        ends_at=past_end,
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 500_000, "total_paise": 1_680_000},
        total_paise=1_680_000,
    )
    # Recent event ended 10 hours ago -> NOT yet due (<72h)
    b2 = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        starts_at=datetime.now(UTC) - timedelta(hours=14),
        ends_at=datetime.now(UTC) - timedelta(hours=10),
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 500_000, "total_paise": 1_680_000},
        total_paise=1_680_000,
    )
    seeded_db.add_all([b1, b2])
    await seeded_db.flush()

    for b in (b1, b2):
        oid = (
            await a04_client.post(
                "/api/v1/payments/orders", headers=r_headers, json={"booking_id": str(b.id)}
            )
        ).json()["checkout"]["order_id"]
        await a04_client.post(
            f"/api/v1/dev/mock-checkout/{oid}/complete", json={"action": "upi_success"}
        )

    # Permission check: coordinator lacks deposits.release
    deny = await a04_client.get("/api/v1/staff/deposits/due", headers=c_headers)
    assert deny.status_code == 403

    due_resp = await a04_client.get("/api/v1/staff/deposits/due", headers=f_headers)
    assert due_resp.status_code == 200
    due_items = due_resp.json()["items"]
    due_booking_ids = {item["booking_id"] for item in due_items}
    assert str(b1.id) in due_booking_ids
    assert str(b2.id) not in due_booking_ids

    dep1 = next(item for item in due_items if item["booking_id"] == str(b1.id))

    # Over-deduction fails 409
    bad_rel = await a04_client.post(
        f"/api/v1/staff/deposits/{dep1['id']}/release",
        headers=f_headers,
        json={"deductions": [{"reason": "Excessive claim", "amount_paise": 600_000}]},
    )
    assert bad_rel.status_code == 409
    assert bad_rel.json()["code"] == ErrorCode.REFUND_NOT_ALLOWED

    # Release with itemised deduction (150_000 deducted, 350_000 refunded)
    fake_adapters.email.sent.clear()
    rel_resp = await a04_client.post(
        f"/api/v1/staff/deposits/{dep1['id']}/release",
        headers=f_headers,
        json={
            "deductions": [
                {"reason": "Broken wireless microphone stand", "amount_paise": 150_000}
            ],
            "notes": "Post-event inspection by coordinator",
        },
    )
    assert rel_resp.status_code == 200
    rdata = rel_resp.json()
    assert rdata["status"] == DepositStatus.PARTIALLY_RELEASED.value
    assert rdata["released_amount_paise"] == 350_000
    assert rdata["refund_id"] is not None
    assert any("Broken wireless microphone stand" in m["body_text"] for m in fake_adapters.email.sent)

    # Forfeit deposit 2
    dep2 = (
        await seeded_db.execute(select(Deposit).where(Deposit.booking_id == b2.id))
    ).scalar_one()
    forfeit_resp = await a04_client.post(
        f"/api/v1/staff/deposits/{dep2.id}/forfeit",
        headers=f_headers,
        json={"reason": "Stage flooring damage exceeding security deposit"},
    )
    assert forfeit_resp.status_code == 200
    assert forfeit_resp.json()["status"] == DepositStatus.FORFEITED.value
    assert forfeit_resp.json()["released_amount_paise"] == 0


async def test_pending_razorpay_refund_and_cancellation_refund_service(
    a04_client: AsyncClient,
    seeded_db: AsyncSession,
    redis_client,
    test_settings: Settings,
    fake_adapters,
) -> None:
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    venue = VenueFactory.build(name="CSC Seminar Hall", booking_mode="instant")
    seeded_db.add(venue)
    await seeded_db.flush()

    booking = BookingFactory.build(
        user_id=renter.id,
        venue_id=venue.id,
        starts_at=datetime.now(UTC) + timedelta(days=10),
        ends_at=datetime.now(UTC) + timedelta(days=10, hours=4),
        status=BookingStatus.CONFIRMED.value,
        price_snapshot={"rental_paise": 1_000_000, "deposit_paise": 200_000, "total_paise": 1_200_000},
        total_paise=1_200_000,
    )
    seeded_db.add(booking)
    await seeded_db.flush()

    payment = Payment(
        booking_id=booking.id,
        provider="razorpay",
        razorpay_order_id="order_rzp_pending_ref",
        razorpay_payment_id="pay_rzp_pending_ref",
        amount_paise=1_200_000,
        currency="INR",
        status=PaymentStatus.CAPTURED.value,
        method="card",
    )
    seeded_db.add(payment)
    await seeded_db.flush()

    # Pending refund updated via refund.processed webhook
    pending_refund = Refund(
        payment_id=payment.id,
        booking_id=booking.id,
        razorpay_refund_id="rfnd_rzp_pending_001",
        amount_paise=600_000,
        reason="Delayed bank refund",
        status=RefundStatus.PENDING.value,
    )
    seeded_db.add(pending_refund)
    await seeded_db.flush()

    provider: MockPaymentProvider = fake_adapters.payment
    wh_payload = {
        "entity": "event",
        "event": "refund.processed",
        "payload": {
            "refund": {
                "entity": {
                    "id": "rfnd_rzp_pending_001",
                    "payment_id": "pay_rzp_pending_ref",
                    "amount": 600_000,
                    "status": "processed",
                }
            }
        },
        "created_at": 1796881000,
    }
    raw = json.dumps(wh_payload).encode("utf-8")
    wh = await a04_client.post(
        "/api/v1/webhooks/razorpay",
        content=raw,
        headers={
            "X-Razorpay-Signature": provider.sign_webhook(raw),
            "X-Razorpay-Event-Id": "evt_rfnd_001",
        },
    )
    assert wh.status_code == 200
    await seeded_db.refresh(pending_refund)
    await seeded_db.refresh(payment)
    assert pending_refund.status == RefundStatus.PROCESSED.value
    assert payment.status == PaymentStatus.PARTIALLY_REFUNDED.value

    # Cancellation refund service on remaining 600_000
    breakdown, cancel_ref = await RefundService.issue_cancellation_refund(
        seeded_db,
        redis_client,
        test_settings,
        fake_adapters.registry,
        booking=booking,
        venue=venue,
        reason="Renter cancelled >7 days ahead",
        actor=renter,
    )
    assert breakdown.refund_percent == 100
    assert cancel_ref is not None
    assert cancel_ref.amount_paise == 600_000
