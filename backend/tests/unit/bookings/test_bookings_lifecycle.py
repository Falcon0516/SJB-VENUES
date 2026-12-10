"""Tests for booking lifecycles, cancel/reschedule math, passes, priority/override, jobs, and RBAC matrix."""

import uuid
from datetime import UTC, datetime, timedelta

from freezegun import freeze_time as _freeze_time
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    BookingMode,
    BookingStatus,
    ErrorCode,
    PaymentStatus,
)
from app.core.models.bookings import Booking
from app.core.models.payments import Payment, Refund
from app.modules.bookings.service import compute_cancellation_refund_math
from app.workers.jobs.bookings import (
    run_complete_bookings,
    run_expire_holds,
    run_expire_payment_deadlines,
    run_expire_stale_requests,
    run_reminders,
    run_sla_nudges,
)
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    build_a03_test_app,
    create_coordinator_with_token,
    login_renter,
    login_staff,
    open_a03_client,
    seed_addon_for_venue,
    seed_venue_with_rates,
)


def test_cancellation_refund_tier_boundaries_and_worked_example() -> None:
    """Verify exact boundaries at 168h and 48h and the Rs 40,000 -> Rs 20,000 worked example."""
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
    snap = {"rental_paise": 4_000_000, "deposit_paise": 500_000}

    # Exactly 168.0 hours -> 100%
    pct, _eb, _nr, fee_ref, dep_ref, tot = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=168.0,
        price_snapshot=snap,
        paid_paise=4_500_000,
        already_refunded_paise=0,
        deposit_paise=500_000,
    )
    assert pct == 100
    assert fee_ref == 4_000_000
    assert dep_ref == 500_000
    assert tot == 4_500_000

    # 167.9 hours -> 50% (Rs 20,000 on Rs 40,000 + deposit)
    pct, _eb, _nr, fee_ref, dep_ref, tot = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=167.9,
        price_snapshot=snap,
        paid_paise=4_500_000,
        already_refunded_paise=0,
        deposit_paise=500_000,
    )
    assert pct == 50
    assert fee_ref == 2_000_000
    assert dep_ref == 500_000
    assert tot == 2_500_000

    # Exactly 48.0 hours -> 50%
    pct, _eb, _nr, fee_ref, dep_ref, tot = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=48.0,
        price_snapshot=snap,
        paid_paise=4_500_000,
        already_refunded_paise=0,
        deposit_paise=500_000,
    )
    assert pct == 50
    assert fee_ref == 2_000_000

    # 47.9 hours -> 0% on fee, deposit still refundable
    pct, _eb, _nr, fee_ref, dep_ref, tot = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=47.9,
        price_snapshot=snap,
        paid_paise=4_500_000,
        already_refunded_paise=0,
        deposit_paise=500_000,
    )
    assert pct == 0
    assert fee_ref == 0
    assert dep_ref == 500_000
    assert tot == 500_000

    # Staff-initiated cancel at 10 hours -> 100% via staff_initiated_refund_percent
    pct, _eb, _nr, fee_ref, dep_ref, tot = compute_cancellation_refund_math(
        cancellation_cfg=cfg,
        hours_before_start=10.0,
        price_snapshot=snap,
        paid_paise=4_500_000,
        already_refunded_paise=0,
        deposit_paise=500_000,
        initiated_by_staff=True,
    )
    assert pct == 100
    assert tot == 4_500_000


async def test_instant_and_request_lifecycle_idempotency_reschedule_cancel_and_pass(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    with _freeze_time("2026-12-10T04:00:00Z"):
        app = build_a03_test_app(
            test_settings=test_settings,
            db_session=seeded_db,
            redis_client=redis_client,
            fake_adapters=fake_adapters,
        )
        instant_venue = await seed_venue_with_rates(
            seeded_db,
            slug="board-room-inst",
            name="Board Room",
            capacity=24,
            booking_mode=BookingMode.INSTANT,
            hourly_paise=300_000,
            half_day_paise=1_000_000,
            full_day_paise=1_800_000,
            cleaning_fee_paise=100_000,
        )
        req_venue = await seed_venue_with_rates(
            seeded_db,
            slug="gallery-req",
            name="SJBIT Gallery",
            capacity=150,
            booking_mode=BookingMode.REQUEST,
            hourly_paise=400_000,
            half_day_paise=1_200_000,
            full_day_paise=2_000_000,
        )
        mic = await seed_addon_for_venue(
            seeded_db, venue=instant_venue, slug="mic-inst", name="Wireless Mic", stock=10, price_paise=50_000
        )
        await seeded_db.commit()

        async with await open_a03_client(app) as client:
            renter_tok = await login_renter(client)
            admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")

            # 1. Instant mode create + Idempotency replay + Idempotency conflict + PRICE_CHANGED
            payload = {
                "venue_id": str(instant_venue.id),
                "starts_at": "2026-12-15T04:30:00Z",  # 10:00 IST (5 days ahead = 120h)
                "ends_at": "2026-12-15T07:30:00Z",    # 3h
                "attendees": 15,
                "addons": [{"addon_id": str(mic.id), "qty": 2}],
                "event_details": {"title": "Board Review"},
            }
            r1 = await client.post(
                "/api/v1/bookings",
                json=payload,
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "idem-inst-1"},
            )
            assert r1.status_code == 201, r1.text
            b_inst = r1.json()
            assert b_inst["status"] == BookingStatus.PAYMENT_PENDING.value
            assert b_inst["hold_expires_at"] is not None
            assert b_inst["deposit"] is not None

            # Idempotency replay returns same booking ID
            r1_replay = await client.post(
                "/api/v1/bookings",
                json=payload,
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "idem-inst-1"},
            )
            assert r1_replay.status_code == 201
            assert r1_replay.json()["id"] == b_inst["id"]

            # Idempotency conflict with changed payload -> 409 IDEMPOTENCY_CONFLICT
            r1_conflict = await client.post(
                "/api/v1/bookings",
                json={**payload, "attendees": 20},
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "idem-inst-1"},
            )
            assert r1_conflict.status_code == 409
            assert r1_conflict.json()["code"] == ErrorCode.IDEMPOTENCY_CONFLICT

            # Stale quote_hash -> 409 PRICE_CHANGED
            r_price = await client.post(
                "/api/v1/bookings",
                json={
                    **payload,
                    "starts_at": "2026-12-16T04:30:00Z",
                    "ends_at": "2026-12-16T07:30:00Z",
                    "quote_hash": "0000stalehash",
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "idem-price-bad"},
            )
            assert r_price.status_code == 409
            assert r_price.json()["code"] == ErrorCode.PRICE_CHANGED

            # Simulate payment capture on b_inst -> confirmed -> pass & verify -> reschedule -> cancel-preview & cancel
            b_inst_row = (
                await seeded_db.execute(select(Booking).where(Booking.id == uuid.UUID(b_inst["id"])))
            ).scalar_one()
            b_inst_row.status = BookingStatus.CONFIRMED.value
            b_inst_row.confirmed_at = datetime.now(UTC)
            pay_row = Payment(
                booking_id=b_inst_row.id,
                provider="mock",
                razorpay_order_id="order_mock_123",
                razorpay_payment_id="pay_mock_123",
                amount_paise=b_inst_row.total_paise,
                status=PaymentStatus.CAPTURED.value,
                method="upi",
                captured_at=datetime.now(UTC),
            )
            seeded_db.add(pay_row)
            await seeded_db.commit()

            # Pass & QR verification
            pass_resp = await client.get(
                f"/api/v1/bookings/{b_inst['id']}/pass",
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert pass_resp.status_code == 200
            token = pass_resp.json()["token"]
            ver_ok = await client.get(
                f"/api/v1/pass/verify/{token}",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert ver_ok.status_code == 200
            assert ver_ok.json()["valid"] is True
            assert ver_ok.json()["reference"] == b_inst["reference"]

            ver_bad = await client.get(
                "/api/v1/pass/verify/tampered.signature",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert ver_bad.status_code == 200
            assert ver_bad.json()["valid"] is False

            # Reschedule to longer duration (4h instead of 3h) -> additional_payment_due_paise > 0
            resched_more = await client.post(
                f"/api/v1/bookings/{b_inst['id']}/reschedule",
                json={
                    "starts_at": "2026-12-16T04:30:00Z",
                    "ends_at": "2026-12-16T08:30:00Z",
                    "reason": "Need one extra hour",
                },
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert resched_more.status_code == 200, resched_more.text
            assert resched_more.json()["additional_payment_due_paise"] > 0

            # Cancel preview + cancel executes refund & restocks add-on
            preview = await client.get(
                f"/api/v1/bookings/{b_inst['id']}/cancel-preview",
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert preview.status_code == 200
            assert preview.json()["refund_percent"] == 50  # 144h ahead >= 48h

            cancel_resp = await client.post(
                f"/api/v1/bookings/{b_inst['id']}/cancel",
                json={"reason": "Board postponed"},
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert cancel_resp.status_code == 200, cancel_resp.text
            assert cancel_resp.json()["status"] == BookingStatus.CANCELLED.value
            assert cancel_resp.json()["refund_paise"] > 0
            await seeded_db.refresh(mic)
            assert mic.stock == 10

            # Verify Refund row exists in DB
            ref_rows = (
                await seeded_db.execute(select(Refund).where(Refund.booking_id == b_inst_row.id))
            ).scalars().all()
            assert len(ref_rows) == 1

            # 2. Request mode: draft -> submit -> approve_with_conditions -> acknowledge -> callback -> reschedule cheaper (partial refund)
            draft_resp = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(req_venue.id),
                    "starts_at": "2026-12-18T04:30:00Z",
                    "ends_at": "2026-12-18T08:30:00Z",
                    "attendees": 60,
                    "save_as_draft": True,
                    "event_details": {"title": "Gallery Expo"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "draft-1"},
            )
            assert draft_resp.status_code == 201
            draft_id = draft_resp.json()["id"]
            assert draft_resp.json()["status"] == "draft"

            sub_resp = await client.post(
                f"/api/v1/bookings/{draft_id}/submit",
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert sub_resp.status_code == 200
            assert sub_resp.json()["status"] == "requested"

            apv = await client.post(
                f"/api/v1/staff/bookings/{draft_id}/decision",
                json={
                    "action": "approve_with_conditions",
                    "conditions": ["No pins on walls"],
                    "expected_version": sub_resp.json()["version"],
                },
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert apv.status_code == 200
            assert apv.json()["status"] == "approved"

            ack = await client.post(
                f"/api/v1/bookings/{draft_id}/acknowledge-conditions",
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert ack.status_code == 200
            assert ack.json()["conditions_acknowledged_at"] is not None

            cb = await client.post(
                f"/api/v1/bookings/{draft_id}/callback-request",
                json={"preferred_slot": "11:00 AM", "notes": "Need parking info"},
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert cb.status_code == 201

            # Reschedule cheaper (1h instead of 4h) after captured payment -> partial refund!
            draft_row = (
                await seeded_db.execute(select(Booking).where(Booking.id == uuid.UUID(draft_id)))
            ).scalar_one()
            draft_row.status = BookingStatus.CONFIRMED.value
            seeded_db.add(
                Payment(
                    booking_id=draft_row.id,
                    provider="mock",
                    razorpay_order_id="order_mock_456",
                    razorpay_payment_id="pay_mock_456",
                    amount_paise=draft_row.total_paise,
                    status=PaymentStatus.CAPTURED.value,
                    method="card",
                    captured_at=datetime.now(UTC),
                )
            )
            await seeded_db.commit()

            resched_cheaper = await client.post(
                f"/api/v1/bookings/{draft_id}/reschedule",
                json={
                    "starts_at": "2026-12-19T04:30:00Z",
                    "ends_at": "2026-12-19T05:30:00Z",
                    "reason": "Shortened session",
                },
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert resched_cheaper.status_code == 200, resched_cheaper.text
            assert resched_cheaper.json()["refund_issued_paise"] > 0

            # Renter bookings list tabs
            tabs_resp = await client.get(
                "/api/v1/bookings?tab=upcoming",
                headers={"Authorization": f"Bearer {renter_tok}"},
            )
            assert tabs_resp.status_code == 200
            assert any(item["id"] == draft_id for item in tabs_resp.json()["items"])


async def test_priority_reservations_overrides_internal_and_background_jobs(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    with _freeze_time("2026-12-10T04:00:00Z"):
        app = build_a03_test_app(
            test_settings=test_settings,
            db_session=seeded_db,
            redis_client=redis_client,
            fake_adapters=fake_adapters,
        )
        venue = await seed_venue_with_rates(
            seeded_db, slug="prio-aud", name="Priority Auditorium", capacity=800
        )
        await seeded_db.commit()

        async with await open_a03_client(app) as client:
            renter_tok = await login_renter(client)
            principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")
            admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")

            # Renter books slot
            bk = (
                await client.post(
                    "/api/v1/bookings",
                    json={
                        "venue_id": str(venue.id),
                        "starts_at": "2026-12-15T04:30:00Z",
                        "ends_at": "2026-12-15T07:30:00Z",
                        "attendees": 100,
                        "event_details": {"title": "External Expo"},
                    },
                    headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "prio-bk"},
                )
            ).json()

            # Principal creates priority reservation -> flags overlapping booking, notifies renter
            prio = await client.post(
                "/api/v1/staff/priority-reservations",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-15T05:00:00Z",
                    "ends_at": "2026-12-15T08:00:00Z",
                    "title": "VTU Vice Chancellor Visit",
                },
                headers={"Authorization": f"Bearer {principal_tok}"},
            )
            assert prio.status_code == 201, prio.text
            assert len(prio.json()["affected_bookings"]) == 1
            assert prio.json()["affected_bookings"][0]["booking_id"] == bk["id"]
            assert prio.json()["affected_bookings"][0]["refund_percent"] == 100

            # Undo priority reservation works cleanly
            undo_prio = await client.post(
                f"/api/v1/staff/priority-reservations/{prio.json()['block_id']}/undo",
                json={"undo_token": prio.json()["undo_token"]},
                headers={"Authorization": f"Bearer {principal_tok}"},
            )
            assert undo_prio.status_code == 204

            # Internal booking created by Administration staff (per bookings.internal_create matrix) -> price 0, confirmed, is_internal=True
            internal_resp = await client.post(
                "/api/v1/staff/bookings/internal",
                json={
                    "venue_id": str(venue.id),
                    "starts_at": "2026-12-16T04:30:00Z",
                    "ends_at": "2026-12-16T07:30:00Z",
                    "title": "Department Orientation",
                    "attendees": 200,
                },
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
            assert internal_resp.status_code == 201, internal_resp.text
            assert internal_resp.json()["total_paise"] == 0
            assert internal_resp.json()["status"] == "confirmed"

            # Principal override force_approve -> move_schedule
            ov1 = await client.post(
                f"/api/v1/staff/bookings/{bk['id']}/override",
                json={"action": "force_approve", "reason": "Principal cleared external expo manually."},
                headers={"Authorization": f"Bearer {principal_tok}"},
            )
            assert ov1.status_code == 200
            assert ov1.json()["status"] == "approved"

            ov2 = await client.post(
                f"/api/v1/staff/bookings/{bk['id']}/override",
                json={
                    "action": "move_schedule",
                    "reason": "Principal moved expo to afternoon slot.",
                    "starts_at": "2026-12-15T09:00:00Z",
                    "ends_at": "2026-12-15T12:00:00Z",
                },
                headers={"Authorization": f"Bearer {principal_tok}"},
            )
            assert ov2.status_code == 200

        # Background jobs verification (all 6 jobs + idempotency)
        now = datetime(2026, 12, 10, 4, 0, tzinfo=UTC)
        renter_user = (
            await seeded_db.execute(select(Booking).where(Booking.id == uuid.UUID(bk["id"])))
        ).scalar_one().user_id

        b_hold = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now + timedelta(days=20),
            ends_at=now + timedelta(days=20, hours=2),
            buffer_minutes=30,
            status=BookingStatus.PAYMENT_PENDING.value,
            hold_expires_at=now - timedelta(minutes=1),
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        b_pay_exp = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now + timedelta(days=21),
            ends_at=now + timedelta(days=21, hours=2),
            buffer_minutes=30,
            status=BookingStatus.APPROVED.value,
            payment_deadline=now - timedelta(minutes=5),
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        b_stale = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now + timedelta(days=22),
            ends_at=now + timedelta(days=22, hours=2),
            buffer_minutes=30,
            status=BookingStatus.REQUESTED.value,
            submitted_at=now - timedelta(hours=130),
            approval_policy_snapshot={"auto_expire_hours": 120, "sla_hours": 48},
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        b_done = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now - timedelta(hours=5),
            ends_at=now - timedelta(hours=1),
            buffer_minutes=30,
            status=BookingStatus.CONFIRMED.value,
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        b_rem24 = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now + timedelta(hours=12),
            ends_at=now + timedelta(hours=14),
            buffer_minutes=30,
            status=BookingStatus.CONFIRMED.value,
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        b_sla = Booking(
            user_id=renter_user,
            venue_id=venue.id,
            renter_type="external_organisation",
            starts_at=now + timedelta(days=25),
            ends_at=now + timedelta(days=25, hours=2),
            buffer_minutes=30,
            status=BookingStatus.REQUESTED.value,
            submitted_at=now - timedelta(hours=60),
            approval_policy_snapshot={"auto_expire_hours": 120, "sla_hours": 48},
            price_snapshot={"total_paise": 100_000},
            total_paise=100_000,
        )
        seeded_db.add_all([b_hold, b_pay_exp, b_stale, b_done, b_rem24, b_sla])
        await seeded_db.commit()

        assert await run_expire_holds(seeded_db, redis_client, fake_adapters.registry, now=now) == 1
        assert await run_expire_payment_deadlines(seeded_db, redis_client, fake_adapters.registry, now=now) == 1
        assert await run_expire_stale_requests(seeded_db, redis_client, fake_adapters.registry, now=now) == 1
        assert await run_complete_bookings(seeded_db, redis_client, fake_adapters.registry, now=now) == 1
        assert await run_reminders(seeded_db, redis_client, fake_adapters.registry, now=now) >= 1
        assert await run_sla_nudges(seeded_db, redis_client, fake_adapters.registry, now=now) == 1

        # Second run is idempotent (0 duplicates)
        assert await run_expire_holds(seeded_db, redis_client, fake_adapters.registry, now=now) == 0
        assert await run_reminders(seeded_db, redis_client, fake_adapters.registry, now=now) == 0
        assert await run_sla_nudges(seeded_db, redis_client, fake_adapters.registry, now=now) == 0


async def test_a03_staff_permission_matrix(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    """Verify 401 unauth, 403 renter, 403 missing permission, and allowed role on every A03 staff/admin route."""
    app = build_a03_test_app(
        test_settings=test_settings,
        db_session=seeded_db,
        redis_client=redis_client,
        fake_adapters=fake_adapters,
    )
    v_allowed = await seed_venue_with_rates(seeded_db, slug="perm-v1", name="Perm Hall 1")
    v_other = await seed_venue_with_rates(seeded_db, slug="perm-v2", name="Perm Hall 2")
    _coord, coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=v_allowed)
    await seeded_db.commit()

    async with await open_a03_client(app) as client:
        renter_tok = await login_renter(client)
        super_tok = await login_staff(client, "super@sjbit.local", "SjbSuper@2026!")
        admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.local", "SjbFinance@2026!")

        rand_id = str(uuid.uuid4())
        cases: list[tuple[str, str, dict | None, str, str]] = [
            ("GET", "/api/v1/staff/calendar?from=2026-12-15&to=2026-12-16", None, admin_tok, finance_tok),
            ("GET", "/api/v1/staff/blocks", None, admin_tok, finance_tok),
            ("POST", "/api/v1/staff/blocks", {"venue_id": str(v_allowed.id), "starts_at": "2026-12-20T05:00:00Z", "ends_at": "2026-12-20T06:00:00Z", "reason": "maintenance"}, admin_tok, finance_tok),
            ("DELETE", f"/api/v1/staff/blocks/{rand_id}", None, admin_tok, finance_tok),
            ("GET", "/api/v1/admin/blocks", None, admin_tok, finance_tok),
            ("POST", "/api/v1/admin/blocks", {"venue_id": str(v_allowed.id), "starts_at": "2026-12-21T05:00:00Z", "ends_at": "2026-12-21T06:00:00Z", "reason": "maintenance"}, admin_tok, finance_tok),
            ("DELETE", f"/api/v1/admin/blocks/{rand_id}", None, admin_tok, finance_tok),
            ("GET", "/api/v1/admin/escalation-rules", None, super_tok, admin_tok),
            ("POST", "/api/v1/admin/escalation-rules/test", {"attendees": 100}, super_tok, admin_tok),
            ("GET", "/api/v1/admin/approval-policies", None, super_tok, admin_tok),
            ("GET", "/api/v1/staff/saved-views", None, admin_tok, finance_tok),
            ("GET", "/api/v1/staff/bookings", None, admin_tok, finance_tok),
            ("GET", f"/api/v1/staff/bookings/{rand_id}", None, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/decision", {"action": "approve", "expected_version": 1}, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/decision/undo", {"undo_token": "tok_invalid_1234"}, admin_tok, finance_tok),
            ("POST", "/api/v1/staff/bookings/bulk-decision", {"items": [{"booking_id": rand_id, "expected_version": 1}], "action": "approve"}, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/notes", {"note": "test"}, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/call-log", {"outcome": "ok"}, admin_tok, finance_tok),
            ("POST", "/api/v1/staff/bookings/internal", {"venue_id": str(v_allowed.id), "starts_at": "2026-12-22T05:00:00Z", "ends_at": "2026-12-22T06:00:00Z", "title": "Internal Meet"}, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/cancel", {"reason": "staff cancel"}, admin_tok, finance_tok),
            ("POST", f"/api/v1/staff/bookings/{rand_id}/override", {"action": "force_approve", "reason": "Principal override check"}, principal_tok, admin_tok),
            ("POST", "/api/v1/staff/priority-reservations", {"venue_id": str(v_allowed.id), "starts_at": "2026-12-23T05:00:00Z", "ends_at": "2026-12-23T06:00:00Z", "title": "Convocation"}, principal_tok, admin_tok),
            ("GET", "/api/v1/pass/verify/bad.token", None, admin_tok, finance_tok),
        ]

        for method, path, body, allowed_tok, denied_tok in cases:
            r_unauth = await client.request(method, path, json=body)
            assert r_unauth.status_code == 401, (method, path, r_unauth.text)

            r_renter = await client.request(
                method, path, json=body, headers={"Authorization": f"Bearer {renter_tok}"}
            )
            assert r_renter.status_code == 403, (method, path, r_renter.text)

            r_denied = await client.request(
                method, path, json=body, headers={"Authorization": f"Bearer {denied_tok}"}
            )
            assert r_denied.status_code == 403, (method, path, r_denied.text)

            r_allowed = await client.request(
                method, path, json=body, headers={"Authorization": f"Bearer {allowed_tok}"}
            )
            assert r_allowed.status_code in {200, 201, 204, 404, 409}, (
                method,
                path,
                r_allowed.status_code,
                r_allowed.text,
            )

        # Venue coordinator cannot create internal booking on unassigned venue
        coord_unassigned = await client.post(
            "/api/v1/staff/bookings/internal",
            json={
                "venue_id": str(v_other.id),
                "starts_at": "2026-12-24T05:00:00Z",
                "ends_at": "2026-12-24T06:00:00Z",
                "title": "Blocked Scope",
            },
            headers={"Authorization": f"Bearer {coord_tok}"},
        )
        assert coord_unassigned.status_code == 403
