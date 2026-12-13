"""Tests for approval modes (any_one, sequential, all_required), races, undo, checks, and queue."""

import asyncio
import uuid
from collections.abc import AsyncIterator

from httpx import ASGITransport, AsyncClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.adapters.registry import get_adapters
from app.core.config import get_settings
from app.core.database import get_db
from app.core.enums import (
    ApprovalPolicyMode,
    AuthProvider,
    ErrorCode,
    NotificationDeliveryStatus,
    StaffRoleName,
    UserRoleType,
)
from app.core.models.auth import Profile, StaffTotp, User
from app.core.models.bookings import Booking
from app.core.models.content import NotificationLog
from app.core.models.rbac import StaffRole, UserRole
from app.core.models.venues import ApprovalPolicy
from app.core.redis import get_redis
from app.core.security import encrypt_secret, hash_password
from app.core.seed import deterministic_dev_totp_secret, run_seed_min
from app.main import create_app
from app.workers.jobs.bookings import run_deliver_delayed_notification
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    build_a03_test_app,
    future_ist_slot,
    login_renter,
    login_staff,
    mount_a03_routers,
    open_a03_client,
    seed_addon_for_venue,
    seed_venue_with_rates,
)


async def _ensure_test_role_staff(
    db: AsyncSession,
    *,
    email: str,
    password: str,
    role: StaffRoleName,
) -> None:
    existing = (await db.execute(select(User).where(User.email == email))).scalar_one_or_none()
    if existing is not None:
        return
    role_row = (
        await db.execute(select(StaffRole).where(StaffRole.name == role.value))
    ).scalar_one()
    user = User(
        name=f"Test {role.value}",
        email=email,
        role_type=UserRoleType.STAFF.value,
        auth_providers=[AuthProvider.PASSWORD.value],
        password_hash=hash_password(password),
        is_verified=True,
    )
    db.add(user)
    await db.flush()
    db.add(Profile(user_id=user.id, organisation="SJB Institute of Technology"))
    db.add(UserRole(user_id=user.id, role_id=role_row.id))
    db.add(
        StaffTotp(
            user_id=user.id,
            encrypted_secret=encrypt_secret(deterministic_dev_totp_secret(email)),
            is_enabled=True,
            recovery_codes_hashes=[],
        )
    )
    await db.flush()


async def test_any_one_block_admin_only_and_forward_and_undo(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    app = build_a03_test_app(
        test_settings=test_settings,
        db_session=seeded_db,
        redis_client=redis_client,
        fake_adapters=fake_adapters,
    )
    auditorium = await seed_venue_with_rates(
        seeded_db,
        slug="main-aud-apv",
        name="Main Auditorium",
        capacity=1000,
        tags=["main_auditorium"],
    )
    hall = await seed_venue_with_rates(
        seeded_db,
        slug="seminar-apv",
        name="CSC Seminar Hall",
        capacity=120,
    )
    chairs = await seed_addon_for_venue(
        seeded_db, venue=hall, slug="chairs-apv", name="Extra Chairs", stock=50
    )
    await _ensure_test_role_staff(
        seeded_db,
        email="legacy.admin.test@sjbit.edu.in",
        password="SjbAdmin@2026!",
        role=StaffRoleName.ADMINISTRATION,
    )
    await seeded_db.commit()

    async with await open_a03_client(app) as client:
        renter_tok = await login_renter(client)
        admin_tok = await login_staff(client, "legacy.admin.test@sjbit.edu.in", "SjbAdmin@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")

        # 1. Escalated booking (Main Auditorium -> block_admin_only=True)
        s1, e1 = future_ist_slot(days_ahead=7, start_hour_ist=10, duration_hours=3)
        b_esc = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(auditorium.id),
                    "starts_at": s1.isoformat(),
                    "ends_at": e1.isoformat(),
                    "attendees": 300,
                    "event_details": {"title": "Annual Convocation"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "apv-esc-1"},
            )
        ).json()
        assert b_esc["status"] == "requested"

        # Administration CANNOT approve escalated any_one booking alone -> 403 APPROVAL_STEP_NOT_ALLOWED
        admin_try = await client.post(
            f"/api/v1/staff/bookings/{b_esc['id']}/decision",
            json={"action": "approve", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert admin_try.status_code == 403
        assert admin_try.json()["code"] == ErrorCode.APPROVAL_STEP_NOT_ALLOWED

        # Administration CAN forward to Principal
        fwd = await client.post(
            f"/api/v1/staff/bookings/{b_esc['id']}/decision",
            json={"action": "forward", "note": "Verified hall setup; forwarding to Principal.", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert fwd.status_code == 200
        assert fwd.json()["status"] == "under_review"
        assert fwd.json()["assigned_to_role"] == "principal"
        assert fwd.json()["version"] == 2

        # Principal approves with conditions
        pr_apv = await client.post(
            f"/api/v1/staff/bookings/{b_esc['id']}/decision",
            json={
                "action": "approve_with_conditions",
                "conditions": ["No external sound after 8 PM"],
                "payment_deadline_hours": 12,
                "expected_version": 2,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert pr_apv.status_code == 200, pr_apv.text
        pr_json = pr_apv.json()
        assert pr_json["status"] == "approved"
        assert pr_json["payment_deadline"] is not None
        assert pr_json["undo_token"] is not None

        # Delayed email was NOT delivered yet during the 6s grace window!
        email_count_before_undo = len(fake_adapters.email.sent)

        # Undo within 6s reverts approved -> under_review and cancels delayed notification
        undo_resp = await client.post(
            f"/api/v1/staff/bookings/{b_esc['id']}/decision/undo",
            json={"undo_token": pr_json["undo_token"]},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert undo_resp.status_code == 200, undo_resp.text
        assert undo_resp.json()["status"] == "under_review"
        assert undo_resp.json()["version"] == 4

        # Delayed notification log was marked SKIPPED and worker delivery returns False
        cancel_logs = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == uuid.UUID(b_esc["id"]),
                    NotificationLog.status == NotificationDeliveryStatus.SKIPPED.value,
                )
            )
        ).scalars().all()
        assert len(cancel_logs) >= 1
        assert len(fake_adapters.email.sent) == email_count_before_undo

        # 2. Routine booking -> reject -> undo within 6s -> re-approve -> delayed delivery executes
        s2, e2 = future_ist_slot(days_ahead=8, start_hour_ist=10, duration_hours=3)
        b_hall = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(hall.id),
                    "starts_at": s2.isoformat(),
                    "ends_at": e2.isoformat(),
                    "attendees": 80,
                    "addons": [{"addon_id": str(chairs.id), "qty": 10}],
                    "event_details": {"title": "AI Workshop"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "apv-hall-1"},
            )
        ).json()
        await seeded_db.refresh(chairs)
        assert chairs.stock == 40

        # Reject with short reason -> 422 VALIDATION_ERROR
        bad_rej = await client.post(
            f"/api/v1/staff/bookings/{b_hall['id']}/decision",
            json={"action": "reject", "reason": "No", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert bad_rej.status_code == 422

        # Valid reject -> restocks add-ons + issues undo token
        rej = await client.post(
            f"/api/v1/staff/bookings/{b_hall['id']}/decision",
            json={"action": "reject", "reason": "Insufficient event schedule details provided.", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert rej.status_code == 200
        assert rej.json()["status"] == "rejected"
        await seeded_db.refresh(chairs)
        assert chairs.stock == 50

        # Undo rejection within 6s -> re-locks add-on stock and restores requested!
        undo_rej = await client.post(
            f"/api/v1/staff/bookings/{b_hall['id']}/decision/undo",
            json={"undo_token": rej.json()["undo_token"]},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert undo_rej.status_code == 200
        assert undo_rej.json()["status"] == "requested"
        await seeded_db.refresh(chairs)
        assert chairs.stock == 40

        # Now approve for real and execute delayed delivery job
        final_apv = await client.post(
            f"/api/v1/staff/bookings/{b_hall['id']}/decision",
            json={"action": "approve", "expected_version": 3},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert final_apv.status_code == 200
        assert final_apv.json()["status"] == "approved"

        # Simulate ARQ delayed worker running after 6 seconds
        queued_log = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == uuid.UUID(b_hall["id"]),
                    NotificationLog.status == NotificationDeliveryStatus.QUEUED.value,
                )
            )
        ).scalar_one()
        assert queued_log.provider_message_id and queued_log.provider_message_id.startswith("undo:")
        cancel_token_id = queued_log.provider_message_id.split("undo:", 1)[1]
        delivered = await run_deliver_delayed_notification(
            seeded_db, redis_client, fake_adapters.registry, cancel_token_id
        )
        assert delivered is True
        assert any("approved" in m["subject"].lower() for m in fake_adapters.email.sent)

        # Undo after notification delivery must fail with 409 CONFLICT
        late_undo = await client.post(
            f"/api/v1/staff/bookings/{b_hall['id']}/decision/undo",
            json={"undo_token": final_apv.json()["undo_token"]},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert late_undo.status_code == 409


async def test_sequential_and_all_required_and_request_changes_and_queue(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    app = build_a03_test_app(
        test_settings=test_settings,
        db_session=seeded_db,
        redis_client=redis_client,
        fake_adapters=fake_adapters,
    )
    seq_policy = (
        await seeded_db.execute(
            select(ApprovalPolicy).where(ApprovalPolicy.name == "Administration then Principal")
        )
    ).scalar_one()

    all_req_policy = ApprovalPolicy(
        name="Both Required (Any Order)",
        mode=ApprovalPolicyMode.ALL_REQUIRED.value,
        steps=[
            {"order": 1, "role": StaffRoleName.ADMINISTRATION.value},
            {"order": 1, "role": StaffRoleName.PRINCIPAL.value},
        ],
        reject_by_any=True,
        sla_hours=48,
        auto_expire_hours=120,
        payment_deadline_hours=24,
        is_default=False,
        is_active=True,
    )
    seeded_db.add(all_req_policy)
    await seeded_db.flush()

    await _ensure_test_role_staff(
        seeded_db,
        email="legacy.admin.test@sjbit.edu.in",
        password="SjbAdmin@2026!",
        role=StaffRoleName.ADMINISTRATION,
    )

    v_seq = await seed_venue_with_rates(
        seeded_db, slug="seq-hall", name="Sequential Hall", approval_policy_id=seq_policy.id
    )
    v_all = await seed_venue_with_rates(
        seeded_db, slug="all-hall", name="All-Required Hall", approval_policy_id=all_req_policy.id
    )
    await seeded_db.commit()

    async with await open_a03_client(app) as client:
        renter_tok = await login_renter(client)
        admin_tok = await login_staff(client, "legacy.admin.test@sjbit.edu.in", "SjbAdmin@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.edu.in", "SjbFinance@2026!")

        s1, e1 = future_ist_slot(days_ahead=9, start_hour_ist=10, duration_hours=3)
        b_seq = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(v_seq.id),
                    "starts_at": s1.isoformat(),
                    "ends_at": e1.isoformat(),
                    "attendees": 60,
                    "event_details": {"title": "Seq Event"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "seq-1"},
            )
        ).json()
        f_early = await client.post(
            f"/api/v1/staff/bookings/{b_seq['id']}/decision",
            json={"action": "approve", "expected_version": 1},
            headers={"Authorization": f"Bearer {finance_tok}"},
        )
        assert f_early.status_code == 403

        # Staff requests changes -> renter edits & resubmits -> keeps approval history!
        req_chg = await client.post(
            f"/api/v1/staff/bookings/{b_seq['id']}/decision",
            json={"action": "request_changes", "reason": "Specify AV needs.", "expected_version": 1},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert req_chg.status_code == 200
        assert req_chg.json()["status"] == "needs_changes"

        patched = await client.patch(
            f"/api/v1/bookings/{b_seq['id']}",
            json={"attendees": 75, "event_details": {"title": "Seq Event Updated", "av": "Projector"}},
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert patched.status_code == 200
        resub = await client.post(
            f"/api/v1/bookings/{b_seq['id']}/submit",
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert resub.status_code == 200
        assert resub.json()["status"] == "requested"
        v_now = resub.json()["version"]

        # Step 1: Administration approves -> under_review awaiting Principal
        step1 = await client.post(
            f"/api/v1/staff/bookings/{b_seq['id']}/decision",
            json={"action": "approve", "expected_version": v_now},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert step1.status_code == 200
        assert step1.json()["status"] == "under_review"
        assert step1.json()["next_actor"] == "principal"
        assert "Step 2 of 2" in step1.json()["approval_progress"]["summary_text"]

        # Step 2: Principal approves -> approved!
        step2 = await client.post(
            f"/api/v1/staff/bookings/{b_seq['id']}/decision",
            json={"action": "approve", "expected_version": step1.json()["version"]},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert step2.status_code == 200
        assert step2.json()["status"] == "approved"

        # All-required: Principal approves first (partial), then Admin approves -> approved!
        s2, e2 = future_ist_slot(days_ahead=10, start_hour_ist=10, duration_hours=3)
        b_all = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(v_all.id),
                    "starts_at": s2.isoformat(),
                    "ends_at": e2.isoformat(),
                    "attendees": 80,
                    "event_details": {"title": "All-Req Event"},
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "all-1"},
            )
        ).json()
        a1 = await client.post(
            f"/api/v1/staff/bookings/{b_all['id']}/decision",
            json={"action": "approve", "expected_version": 1},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert a1.status_code == 200
        assert a1.json()["status"] == "under_review"
        assert a1.json()["approval_progress"]["completed_steps"] == 1
        a2 = await client.post(
            f"/api/v1/staff/bookings/{b_all['id']}/decision",
            json={"action": "approve", "expected_version": a1.json()["version"]},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert a2.status_code == 200
        assert a2.json()["status"] == "approved"

        # Notes, call log, automatic checks, staff queue & saved views
        note_resp = await client.post(
            f"/api/v1/staff/bookings/{b_all['id']}/notes",
            json={"note": "Checked seating plan with estate team."},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert note_resp.status_code == 201
        call_resp = await client.post(
            f"/api/v1/staff/bookings/{b_all['id']}/call-log",
            json={"outcome": "Confirmed timing", "duration_minutes": 4},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert call_resp.status_code == 201

        detail = (
            await client.get(
                f"/api/v1/staff/bookings/{b_all['id']}",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
        ).json()
        check_keys = {c["key"] for c in detail["automatic_checks"]}
        assert check_keys == {
            "time_conflict",
            "capacity_vs_attendance",
            "within_operating_hours",
            "advance_window_ok",
            "documents_complete",
            "blackout_date",
            "addon_stock_ok",
            "renter_verified",
            "repeat_renter_history",
        }
        assert len(detail["notes"]) >= 1
        assert len(detail["call_logs"]) >= 1

        queue = (
            await client.get(
                f"/api/v1/staff/bookings?venue={v_all.id}&q=All-Req",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
        ).json()
        assert len(queue["items"]) == 1

        # Saved views CRUD
        sv_create = await client.post(
            "/api/v1/staff/saved-views",
            json={"name": "Needs Principal Queue", "filters": {"needs_principal": True}},
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert sv_create.status_code == 201
        sv_id = sv_create.json()["id"]
        sv_list = await client.get(
            "/api/v1/staff/saved-views",
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert any(v["id"] == sv_id for v in sv_list.json())
        assert (
            await client.delete(
                f"/api/v1/staff/saved-views/{sv_id}",
                headers={"Authorization": f"Bearer {admin_tok}"},
            )
        ).status_code == 204


async def test_bulk_decision_partial_success_skips_escalated(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    app = build_a03_test_app(
        test_settings=test_settings,
        db_session=seeded_db,
        redis_client=redis_client,
        fake_adapters=fake_adapters,
    )
    routine_v = await seed_venue_with_rates(seeded_db, slug="bulk-routine", name="Routine Room")
    esc_v = await seed_venue_with_rates(
        seeded_db, slug="bulk-esc", name="Main Auditorium", capacity=1000, tags=["main_auditorium"]
    )
    await _ensure_test_role_staff(
        seeded_db,
        email="legacy.admin.test@sjbit.edu.in",
        password="SjbAdmin@2026!",
        role=StaffRoleName.ADMINISTRATION,
    )
    await seeded_db.commit()

    async with await open_a03_client(app) as client:
        renter_tok = await login_renter(client)
        admin_tok = await login_staff(client, "legacy.admin.test@sjbit.edu.in", "SjbAdmin@2026!")

        s1, e1 = future_ist_slot(days_ahead=11, start_hour_ist=10, duration_hours=3)
        b_ok = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(routine_v.id),
                    "starts_at": s1.isoformat(),
                    "ends_at": e1.isoformat(),
                    "attendees": 50,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "bulk-ok"},
            )
        ).json()
        b_esc = (
            await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(esc_v.id),
                    "starts_at": s1.isoformat(),
                    "ends_at": e1.isoformat(),
                    "attendees": 200,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "bulk-esc"},
            )
        ).json()

        bulk_resp = await client.post(
            "/api/v1/staff/bookings/bulk-decision",
            json={
                "action": "approve",
                "items": [
                    {"booking_id": b_ok["id"], "expected_version": 1},
                    {"booking_id": b_esc["id"], "expected_version": 1},
                    {"booking_id": str(uuid.uuid4()), "expected_version": 1},
                ],
            },
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
        assert bulk_resp.status_code == 200
        body = bulk_resp.json()
        assert body["succeeded"] == 1
        assert body["failed"] == 2
        assert body["results"][0]["ok"] is True
        assert body["results"][1]["error_code"] == ErrorCode.APPROVAL_STEP_NOT_ALLOWED
        assert body["results"][2]["error_code"] == ErrorCode.NOT_FOUND


async def test_simultaneous_any_one_approval_race_exactly_one_wins(
    test_db_url: str,
    migrated_db: str,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    """Two staff members decide simultaneously via separate pooled DB sessions: exactly 1 wins, 1 gets ALREADY_DECIDED."""
    _ = migrated_db
    engine = create_async_engine(test_db_url, pool_size=10, max_overflow=5, pool_pre_ping=True)
    session_factory = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    created_venue_id: uuid.UUID | None = None
    created_booking_id: uuid.UUID | None = None
    try:
        async with session_factory() as setup_db:
            await run_seed_min(setup_db)
            venue = await seed_venue_with_rates(
                setup_db,
                slug=f"race-hall-{uuid.uuid4().hex[:8]}",
                name="Race Seminar Hall",
                capacity=120,
            )
            created_venue_id = venue.id
            await setup_db.commit()

        app = create_app(test_settings)
        mount_a03_routers(app, prefix=test_settings.api_prefix)

        async def _pooled_db() -> AsyncIterator[AsyncSession]:
            async with session_factory() as sess:
                yield sess

        app.dependency_overrides[get_db] = _pooled_db
        app.dependency_overrides[get_redis] = lambda: redis_client
        app.dependency_overrides[get_settings] = lambda: test_settings
        app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver") as client:
            renter_tok = await login_renter(client)
            super_tok = await login_staff(client, "super@sjbit.edu.in", "SjbSuper@2026!")
            principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")

            s1, e1 = future_ist_slot(days_ahead=12, start_hour_ist=10, duration_hours=3)
            bk = await client.post(
                "/api/v1/bookings",
                json={
                    "venue_id": str(created_venue_id),
                    "starts_at": s1.isoformat(),
                    "ends_at": e1.isoformat(),
                    "attendees": 40,
                },
                headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": f"race-{uuid.uuid4()}"},
            )
            assert bk.status_code == 201, bk.text
            created_booking_id = uuid.UUID(bk.json()["id"])

            r_admin, r_principal = await asyncio.gather(
                client.post(
                    f"/api/v1/staff/bookings/{created_booking_id}/decision",
                    json={"action": "approve", "expected_version": 1},
                    headers={"Authorization": f"Bearer {super_tok}"},
                ),
                client.post(
                    f"/api/v1/staff/bookings/{created_booking_id}/decision",
                    json={"action": "approve", "expected_version": 1},
                    headers={"Authorization": f"Bearer {principal_tok}"},
                ),
            )
            statuses = sorted([r_admin.status_code, r_principal.status_code])
            assert statuses == [200, 409], (r_admin.text, r_principal.text)
            loser = r_principal if r_admin.status_code == 200 else r_admin
            assert loser.json()["code"] == ErrorCode.ALREADY_DECIDED
            assert loser.json()["details"]["decided_by"] is not None
            assert loser.json()["details"]["decided_at"] is not None
    finally:
        async with session_factory() as cleanup_db:
            if created_booking_id is not None:
                bk_row = await cleanup_db.get(Booking, created_booking_id)
                if bk_row is not None:
                    await cleanup_db.delete(bk_row)
            if created_venue_id is not None:
                from app.core.models.venues import Venue

                v_row = await cleanup_db.get(Venue, created_venue_id)
                if v_row is not None:
                    await cleanup_db.delete(v_row)
            await cleanup_db.commit()
        await engine.dispose()
