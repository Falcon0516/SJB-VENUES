"""Integration tests for HOD SMS hooks, delayed undo full dispatch, Principal broadcast API, renter SSE, and venue HOD fields."""

import json
import uuid
from collections.abc import AsyncIterator
from datetime import timedelta

from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    AppEnv,
    BookingMode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
)
from app.core.models.auth import User
from app.core.models.content import NotificationLog
from app.core.models.system import AuditLog
from app.core.redis import get_redis
from app.core.time import utc_now
from app.main import create_app
from app.modules.bookings import pricing_bridge
from app.modules.realtime.service import publish_staff_event
from app.workers.jobs.bookings import run_deliver_delayed_notification
from app.workers.jobs.notifications import execute_sweep_pending_notifications
from app.workers.jobs.sms_queue import SMS_FIFO_QUEUE_KEY, drain_sms_queue_job
from tests.conftest import FakeAdapterBundle, build_fake_adapters
from tests.unit.bookings.harness import (
    create_coordinator_with_token,
    future_ist_slot,
    login_renter,
    login_staff,
    seed_venue_with_rates,
)


async def _make_client(
    db_session: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncClient:
    app = create_app(test_settings)
    app.state.sse_heartbeat_interval = 0.08

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield db_session

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver")


async def test_booking_approval_hod_hooks_coordinator_fanout_and_delayed_undo_dispatch(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    venue = await seed_venue_with_rates(
        seeded_db,
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        capacity=120,
        booking_mode=BookingMode.REQUEST,
    )
    venue.department_code = "CSE"
    venue.hod_name = "Dr. CSE HOD"
    venue.hod_phone = "9845012345"
    venue.hod_email = "hod.cse@sjbit.edu.in"
    coord_user, _coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=venue)
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        renter_tok = await login_renter(client)
        admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")

        # 1. Create booking -> renter BOOKING_REQUESTED, staff+coordinator REQUEST_RECEIVED_STAFF, HOD SMS queued
        s1, e1 = future_ist_slot(days_ahead=6, start_hour_ist=10, duration_hours=3)
        create_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(venue.id),
                "starts_at": s1.isoformat(),
                "ends_at": e1.isoformat(),
                "attendees": 80,
                "event_details": {"title": "CSE Tech Talk"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "hod-hook-1"},
        )
        assert create_resp.status_code == 201, create_resp.text
        booking_id = uuid.UUID(create_resp.json()["id"])
        booking_ref = create_resp.json()["reference"]

        # Verify coordinator received in-app staff notification via UserVenueAssignment
        coord_in_app = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.user_id == coord_user.id,
                    NotificationLog.channel == NotificationChannel.IN_APP.value,
                )
            )
        ).scalars().all()
        assert len(coord_in_app) == 1

        # Verify HOD SMS queued (<=160 chars) in NotificationLog & Redis sms:fifo_queue
        hod_logs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.recipient == "+919845012345",
                )
            )
        ).scalars().all()
        assert len(hod_logs) == 1
        assert hod_logs[0].status == NotificationDeliveryStatus.QUEUED.value
        assert len(hod_logs[0].body) <= 160
        assert booking_ref in hod_logs[0].body
        assert await redis_client.llen(SMS_FIFO_QUEUE_KEY) >= 1

        # Verify renter in-app list includes booking_reference
        my_notifs = await client.get(
            "/api/v1/me/notifications",
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert my_notifs.status_code == 200
        assert any(item["booking_reference"] == booking_ref for item in my_notifs.json()["items"])

        # 2. Forward to Principal -> Principal notified + HOD alerted
        fwd_resp = await client.post(
            f"/api/v1/staff/bookings/{booking_id}/decision",
            json={"action": "forward", "note": "Needs Principal sign-off", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert fwd_resp.status_code == 200
        principal_user = (
            await seeded_db.execute(select(User).where(User.email == "principal@sjbit.local"))
        ).scalar_one()
        principal_notifs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.user_id == principal_user.id,
                    NotificationLog.event == NotificationEvent.REQUEST_RECEIVED_STAFF.value,
                )
            )
        ).scalars().all()
        assert len(principal_notifs) >= 1

        # 3. Principal approves -> stores full context in notif:pending:{token} -> delayed job runs full dispatch + HOD SMS
        apv_resp = await client.post(
            f"/api/v1/staff/bookings/{booking_id}/decision",
            json={"action": "approve", "expected_version": 2},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert apv_resp.status_code == 200

        undo_row = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.provider_message_id.like("undo:%"),
                )
            )
        ).scalar_one()
        cancel_token_id = str(undo_row.provider_message_id).split("undo:", 1)[1]

        # Ensure sweep_pending_notifications_job skips SMS rows, undo-pending rows, and marks undo-cancelled rows SKIPPED
        cancelled_tok = "tok_cancelled_sweep"
        cancelled_undo_row = NotificationLog(
            id=new_uuid7(),
            booking_id=booking_id,
            event=NotificationEvent.REJECTED.value,
            channel=NotificationChannel.EMAIL.value,
            recipient="renter.org@example.com",
            subject="Should be skipped",
            body="Cancelled during grace window",
            status=NotificationDeliveryStatus.QUEUED.value,
            provider_message_id=f"undo:{cancelled_tok}",
        )
        seeded_db.add(cancelled_undo_row)
        await seeded_db.flush()
        await redis_client.set(f"{pricing_bridge.NOTIF_CANCELLED_PREFIX}{cancelled_tok}", "1", ex=60)

        await execute_sweep_pending_notifications(
            seeded_db, redis_client, fake_adapters.registry
        )
        await seeded_db.refresh(undo_row)
        await seeded_db.refresh(cancelled_undo_row)
        await seeded_db.refresh(hod_logs[0])
        assert undo_row.status == NotificationDeliveryStatus.QUEUED.value
        assert cancelled_undo_row.status == NotificationDeliveryStatus.SKIPPED.value
        assert hod_logs[0].status == NotificationDeliveryStatus.QUEUED.value

        pending_raw = await redis_client.get(f"{pricing_bridge.NOTIF_PENDING_PREFIX}{cancel_token_id}")
        assert pending_raw is not None
        pending_data = json.loads(pending_raw)
        assert pending_data["context"]["booking_ref"] == booking_ref
        assert pending_data["context"]["pay_link"]
        assert pending_data["context"]["action_url"]

        delivered = await run_deliver_delayed_notification(
            seeded_db, redis_client, fake_adapters.registry, cancel_token_id
        )
        assert delivered is True

        # Full multi-channel delivery executed: email sent + in_app delivered + sms queued + HOD sms queued
        approved_logs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.APPROVED_PAY_NOW.value,
                )
            )
        ).scalars().all()
        channels_created = {row.channel for row in approved_logs}
        assert NotificationChannel.EMAIL.value in channels_created
        assert NotificationChannel.IN_APP.value in channels_created
        assert NotificationChannel.SMS.value in channels_created
        assert any("approved" in m["subject"].lower() for m in fake_adapters.email.sent)

        # 4. Internal booking triggers renter + staff + HOD notifications
        s2, e2 = future_ist_slot(days_ahead=9, start_hour_ist=11, duration_hours=2)
        int_resp = await client.post(
            "/api/v1/staff/bookings/internal",
            json={
                "venue_id": str(venue.id),
                "starts_at": s2.isoformat(),
                "ends_at": e2.isoformat(),
                "title": "CSE Department Seminar",
                "attendees": 60,
            },
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert int_resp.status_code == 201
        int_id = uuid.UUID(int_resp.json()["id"])
        int_hod_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == int_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.recipient == "+919845012345",
                )
            )
        ).scalars().all()
        assert len(int_hod_sms) == 1

        # 5. Principal override triggers renter + staff + HOD notifications
        ov_resp = await client.post(
            f"/api/v1/staff/bookings/{booking_id}/override",
            json={"action": "force_confirm", "reason": "Principal confirmed offline receipt"},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert ov_resp.status_code == 200
        ov_logs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.PAYMENT_RECEIVED.value,
                )
            )
        ).scalars().all()
        assert len(ov_logs) >= 2

        # 6. Draft -> submit_booking triggers renter + staff + HOD notifications
        s3, e3 = future_ist_slot(days_ahead=12, start_hour_ist=10, duration_hours=2)
        draft_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(venue.id),
                "starts_at": s3.isoformat(),
                "ends_at": e3.isoformat(),
                "attendees": 50,
                "save_as_draft": True,
                "event_details": {"title": "Draft Workshop"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "hod-draft-1"},
        )
        assert draft_resp.status_code == 201
        draft_id = uuid.UUID(draft_resp.json()["id"])
        sub_resp = await client.post(
            f"/api/v1/bookings/{draft_id}/submit",
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert sub_resp.status_code == 200
        sub_hod_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == draft_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.recipient == "+919845012345",
                )
            )
        ).scalars().all()
        assert len(sub_hod_sms) == 1


async def test_renter_sse_stream_filtering_and_principal_broadcast_api_and_venue_hod(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    cfg = Settings(
        _env_file=None,
        app_env=AppEnv.LOCAL,
        database_url=test_settings.database_url,
        test_database_url=test_settings.test_database_url,
        redis_url=test_settings.redis_url,
        secret_key=test_settings.secret_key,
        sms_rate_limit_seconds=0.0,
        hod_phone_auditorium="9845077777",
    )
    adapters = build_fake_adapters(cfg)
    _ = fake_adapters

    venue = await seed_venue_with_rates(
        seeded_db, slug="main-auditorium", name="Main Auditorium", capacity=900
    )
    _coord, coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=venue)
    await seeded_db.commit()

    renter_user = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    other_renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.person@example.com"))
    ).scalar_one()

    async with await _make_client(seeded_db, redis_client, cfg, adapters) as client:
        renter_tok = await login_renter(client)
        principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")
        admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.local", "SjbFinance@2026!")

        # 1. Venue HOD schema update & AdminVenueRead exposure (hidden from public detail)
        patch_venue = await client.patch(
            f"/api/v1/admin/venues/{venue.id}",
            json={
                "department_code": "AUD",
                "hod_name": "Prof. Auditorium Head",
                "hod_phone": "+919845066666",
                "hod_email": "aud.hod@sjbit.edu.in",
            },
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert patch_venue.status_code == 200, patch_venue.text
        v_admin = patch_venue.json()
        assert v_admin["department_code"] == "AUD"
        assert v_admin["hod_name"] == "Prof. Auditorium Head"
        assert v_admin["hod_phone"] == "+919845066666"
        assert v_admin["hod_email"] == "aud.hod@sjbit.edu.in"

        pub_venue = await client.get(f"/api/v1/venues/{venue.slug}")
        assert pub_venue.status_code == 200
        assert "hod_phone" not in pub_venue.json()

        # 2. Broadcast RBAC checks (finance & coordinator forbidden; principal & admin allowed)
        for denied_tok in (renter_tok, finance_tok, coord_tok):
            r = await client.post(
                "/api/v1/staff/notifications/sms-preview",
                json={"title": "Test", "message": "Hello"},
                headers={"Authorization": f"Bearer {denied_tok}"},
            )
            assert r.status_code == 403

        # 3. SMS preview endpoint
        prev = await client.post(
            "/api/v1/staff/notifications/sms-preview",
            json={
                "title": "Campus Parking Notice",
                "message": "Gate 2 closes at ₹500 fee? No, free entry until 6 PM 🎉",
                "use_ai_condense": False,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert prev.status_code == 200, prev.text
        assert prev.json()["char_count"] <= 160
        assert "Rs.500" in prev.json()["sms_text"]
        assert "🎉" not in prev.json()["sms_text"]

        # 4. Renter SSE token & isolation filtering
        unauth_tok = await client.post("/api/v1/me/stream/token")
        assert unauth_tok.status_code == 401
        staff_on_me = await client.post(
            "/api/v1/me/stream/token",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert staff_on_me.status_code == 403

        me_tok_resp = await client.post(
            "/api/v1/me/stream/token",
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert me_tok_resp.status_code == 200
        stream_token = me_tok_resp.json()["token"]
        assert "/api/v1/me/stream?token=" in me_tok_resp.json()["stream_url"]

        # Publish events: 1 for other renter, 1 staff-only, 1 for this renter
        base_ev = await publish_staff_event(
            redis_client,
            event_type="notification.created",
            payload={"target_user_id": str(other_renter.id), "subject": "Other secret"},
        )
        await publish_staff_event(
            redis_client,
            event_type="request.created",
            payload={"booking_ref": "VH-SECRET"},
        )
        mine_ev = await publish_staff_event(
            redis_client,
            event_type="notification.created",
            payload={"target_user_id": str(renter_user.id), "subject": "Mine only"},
        )
        assert mine_ev > base_ev

        async with client.stream(
            "GET",
            "/api/v1/me/stream",
            params={"token": stream_token, "last_event_id": base_ev - 1, "max_events": 1},
        ) as sse_resp:
            assert sse_resp.status_code == 200
            sse_body = (await sse_resp.aread()).decode("utf-8")
            assert "Mine only" in sse_body
            assert "Other secret" not in sse_body
            assert "VH-SECRET" not in sse_body

        # 5. Principal broadcast to all_renters (in_app + queued SMS) and venue_hod
        bc_renters = await client.post(
            "/api/v1/staff/notifications/broadcast",
            json={
                "title": "Convocation Traffic Advisory",
                "message": "Please arrive 30 mins early via Main Gate.",
                "audience": "all_renters",
                "send_in_app": True,
                "send_sms": True,
                "use_ai_condense": True,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert bc_renters.status_code == 200, bc_renters.text
        bc_data = bc_renters.json()
        assert bc_data["in_app_count"] >= 2
        assert bc_data["sms_queued_count"] >= 2
        assert len(bc_data["sms_preview"]) <= 160

        bc_hod = await client.post(
            "/api/v1/staff/notifications/broadcast",
            json={
                "title": "VIP Visit Alert",
                "message": "Keep Main Auditorium ready by 8 AM.",
                "audience": "venue_hod",
                "venue_id": str(venue.id),
                "send_in_app": False,
                "send_sms": True,
                "use_ai_condense": False,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert bc_hod.status_code == 200
        assert bc_hod.json()["sms_queued_count"] == 1
        assert bc_hod.json()["targets"][0]["phone"] == "+919845066666"

        # Verify AuditLog recorded broadcasts & GET /broadcasts returns them
        hist_resp = await client.get(
            "/api/v1/staff/notifications/broadcasts",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert hist_resp.status_code == 200
        assert len(hist_resp.json()["items"]) == 2
        assert hist_resp.json()["items"][0]["title"] in {
            "VIP Visit Alert",
            "Convocation Traffic Advisory",
        }

        audit_rows = (
            await seeded_db.execute(
                select(AuditLog).where(AuditLog.action == "notifications.broadcast")
            )
        ).scalars().all()
        assert len(audit_rows) == 2

        # 6. GET /sms-queue before & after draining
        q_before = await client.get(
            "/api/v1/staff/notifications/sms-queue",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert q_before.status_code == 200
        assert q_before.json()["pending_queue_depth"] >= 3

        drain_res = await drain_sms_queue_job(
            {}, db=seeded_db, redis=redis_client, adapters=adapters.registry, settings=cfg
        )
        assert drain_res["sent"] >= 3

        q_after = await client.get(
            "/api/v1/staff/notifications/sms-queue",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert q_after.status_code == 200
        assert q_after.json()["pending_queue_depth"] == 0
        assert q_after.json()["daily_sent_count"] >= 3

    _ = (new_uuid7, timedelta, utc_now)


async def test_combined_broadcast_all_renters_plus_custom_phones_and_validation(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    renter_org = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    renter_org.phone = "9845000001"
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")

        # Invalid custom phone with all_renters audience must fail with 422
        bad_resp = await client.post(
            "/api/v1/staff/notifications/broadcast",
            json={
                "title": "Campus Alert",
                "message": "Gate 1 closed today.",
                "audience": "all_renters",
                "custom_phones": ["9845012345", "not-a-phone"],
                "send_in_app": True,
                "send_sms": True,
                "use_ai_condense": False,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert bad_resp.status_code == 422, bad_resp.text

        # Combined all_renters + custom_phones (10-digit + E.164 + duplicate of renter_org)
        ok_resp = await client.post(
            "/api/v1/staff/notifications/broadcast",
            json={
                "title": "Exam Hall Notice",
                "message": "Please carry ID cards for entry.",
                "audience": "all_renters",
                "custom_phones": ["9845012345", "+919845099999", "+919845000001"],
                "send_in_app": True,
                "send_sms": True,
                "use_ai_condense": False,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert ok_resp.status_code == 200, ok_resp.text
        data = ok_resp.json()
        assert data["in_app_count"] >= 2
        target_phones = {t["phone"] for t in data["targets"] if t["phone"]}
        assert "+919845000001" in target_phones
        assert "+919845012345" in target_phones
        assert "+919845099999" in target_phones
        # Deduplicated: +919845000001 queued only once across renter + custom_phones
        queued_sms_rows = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.event == "broadcast",
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        sms_recipients = [row.recipient for row in queued_sms_rows]
        assert sms_recipients.count("+919845000001") == 1
        assert "+919845012345" in sms_recipients
        assert "+919845099999" in sms_recipients


async def test_hod_directory_rbac_persistence_draft_publish_and_booking_sms_routing(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    venue = await seed_venue_with_rates(
        seeded_db,
        slug="sjbit-gallery",
        name="SJBIT Gallery",
        capacity=150,
        booking_mode=BookingMode.REQUEST,
    )
    _coord, coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=venue)
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        super_tok = await login_staff(client, "super@sjbit.local", "SjbSuper@2026!")
        admin_tok = await login_staff(client, "admin@sjbit.local", "SjbAdmin@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.local", "SjbFinance@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.local", "SjbPrincipal@2026!")
        renter_tok = await login_renter(client)

        # 1. RBAC: Only Super Admin allowed; Admin, Coordinator, Finance, Principal, Renter denied 403
        for denied_tok in (admin_tok, coord_tok, finance_tok, principal_tok, renter_tok):
            g = await client.get(
                "/api/v1/staff/notifications/hod-directory",
                headers={"Authorization": f"Bearer {denied_tok}"},
            )
            assert g.status_code == 403, g.text
            p = await client.put(
                "/api/v1/staff/notifications/hod-directory",
                json={"venues": []},
                headers={"Authorization": f"Bearer {denied_tok}"},
            )
            assert p.status_code == 403, p.text

        # 2. Invalid phone validation returns 422
        bad_put = await client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={
                "principal_phone": "123",
                "venues": [],
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert bad_put.status_code == 422, bad_put.text

        # 3. Super Admin saves venue HOD routing + DB principal/admin escalation phones
        put_resp = await client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={
                "principal_phone": "9845077771",
                "admin_office_phone": "+919845077772",
                "venues": [
                    {
                        "venue_id": str(venue.id),
                        "department_code": "GALLERY",
                        "hod_name": "Prof. Gallery Head",
                        "hod_phone": "9845077773",
                        "hod_email": "gallery.hod@sjbit.edu.in",
                    }
                ],
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert put_resp.status_code == 200, put_resp.text
        put_body = put_resp.json()
        assert put_body["principal_phone"] == "+919845077771"
        assert put_body["admin_office_phone"] == "+919845077772"
        matched = [v for v in put_body["venues"] if v["venue_id"] == str(venue.id)]
        assert len(matched) == 1
        assert matched[0]["hod_phone"] == "+919845077773"
        assert matched[0]["department_code"] == "GALLERY"

        get_resp = await client.get(
            "/api/v1/staff/notifications/hod-directory",
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert get_resp.status_code == 200
        assert get_resp.json()["principal_phone"] == "+919845077771"
        assert get_resp.json()["admin_office_phone"] == "+919845077772"

        # 4. Publishing a venue CMS draft preserves saved HOD routing fields
        draft_resp = await client.put(
            f"/api/v1/admin/venues/{venue.id}/draft",
            json={"capacity": 165},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert draft_resp.status_code == 200, draft_resp.text
        conf_tok = draft_resp.json()["confirmation_token"]
        pub_resp = await client.post(
            f"/api/v1/admin/venues/{venue.id}/publish",
            json={"confirmation_token": conf_tok, "change_note": "Updated capacity"},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert pub_resp.status_code == 200, pub_resp.text

        after_pub = await client.get(
            "/api/v1/staff/notifications/hod-directory",
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert after_pub.status_code == 200
        v_after = [v for v in after_pub.json()["venues"] if v["venue_id"] == str(venue.id)][0]
        assert v_after["hod_phone"] == "+919845077773"
        assert v_after["hod_name"] == "Prof. Gallery Head"
        assert v_after["department_code"] == "GALLERY"

        # 5. Subsequent booking routes SMS immediately to updated HOD, Principal, and Admin Office phones
        s1, e1 = future_ist_slot(days_ahead=7, start_hour_ist=10, duration_hours=2)
        booking_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(venue.id),
                "starts_at": s1.isoformat(),
                "ends_at": e1.isoformat(),
                "attendees": 90,
                "event_details": {"title": "Gallery Expo"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "hod-dir-booking-1"},
        )
        assert booking_resp.status_code == 201, booking_resp.text
        booking_id = uuid.UUID(booking_resp.json()["id"])

        sms_logs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        sms_recipients = {row.recipient for row in sms_logs}
        assert "+919845077773" in sms_recipients  # Venue HOD
        assert "+919845077771" in sms_recipients  # Principal escalation
        assert "+919845077772" in sms_recipients  # Admin office escalation

        # 6. Clearing principal_phone to blank string clears DB setting cleanly
        clear_resp = await client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={"principal_phone": "", "venues": []},
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert clear_resp.status_code == 200, clear_resp.text
        assert clear_resp.json()["principal_phone"] is None
