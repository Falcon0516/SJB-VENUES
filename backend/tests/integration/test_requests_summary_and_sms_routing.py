"""Integration tests for staff requests summary/AI 1-liner, 5 demo accounts, HOD directory, and role-based SMS routing."""

import asyncio
import json
import uuid
from collections.abc import AsyncIterator
from datetime import timedelta

from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse, NoneLLMAdapter
from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import (
    BookingMode,
    BookingStatus,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
)
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking
from app.core.models.content import NotificationLog
from app.core.models.payments import Deposit, Payment
from app.core.models.venues import Venue
from app.core.redis import get_redis
from app.core.seed import run_seed_min
from app.core.time import utc_now
from app.main import create_app
from app.modules.notifications.hod_resolver import resolve_venue_sms_targets
from app.workers.jobs.bookings import run_deliver_delayed_notification
from app.workers.jobs.sms_queue import SMS_FIFO_QUEUE_KEY
from scripts.seed_bookings import run_seed_bookings
from scripts.seed_catalog import run_seed_catalog
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    create_coordinator_with_token,
    future_ist_slot,
    login_renter,
    login_staff,
    seed_venue_with_rates,
)


class _StubSummaryLLMAdapter(LLMAdapter):
    def __init__(self, reply: str, delay_seconds: float = 0.0, raise_err: bool = False) -> None:
        self._reply = reply
        self._delay = delay_seconds
        self._raise = raise_err
        self.calls = 0

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        _ = (system_prompt, user_prompt, max_tokens)
        self.calls += 1
        if self._delay > 0:
            await asyncio.sleep(self._delay)
        if self._raise:
            raise RuntimeError("Simulated Groq timeout/error")
        return LLMResponse(
            text=self._reply,
            input_tokens=30,
            output_tokens=20,
            model="qwen/qwen3.8-27b",
            provider="groq",
        )


async def _make_client(
    db_session: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncClient:
    app = create_app(test_settings)

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield db_session

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver")


async def test_five_demo_accounts_requests_preview_and_groq_ai_summary(
    db_session: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    await run_seed_min(db_session)
    await run_seed_catalog(db_session)
    await run_seed_bookings(db_session)

    # 1. Verify all 5 distinct demo accounts & that Rotary Club is ONLY on renter.club
    expected_profiles = {
        "renter.org@example.com": ("+919900000001", "Arjun Mehta", "SJBIT IEEE Student Branch"),
        "renter.person@example.com": ("+919900000002", "Ananya Rao", "Kengeri Fine Arts Collective"),
        "renter.cse@example.com": ("+919900000003", "Dr. Kavitha Shetty", "CSE Research & Dev Forum"),
        "renter.sports@example.com": ("+919900000004", "Vikram Hegde", "Bengaluru District Sports Academy"),
        "renter.club@example.com": ("+919900000005", "Meera Kulkarni", "Rotary Club of Kengeri"),
    }
    for email, (phone, name, org) in expected_profiles.items():
        user = (await db_session.execute(select(User).where(User.email == email))).scalar_one()
        prof = (
            await db_session.execute(select(Profile).where(Profile.user_id == user.id))
        ).scalar_one()
        assert user.phone == phone
        assert user.name == name
        assert prof.organisation == org

    async with await _make_client(db_session, redis_client, test_settings, fake_adapters) as client:
        # 2. All 5 demo phones accept dev OTP 123456
        for phone in (
            "+919900000001",
            "+919900000002",
            "+919900000003",
            "+919900000004",
            "+919900000005",
        ):
            otp_resp = await client.post(
                "/api/v1/auth/phone/verify-otp",
                json={"phone": phone, "code": "123456"},
            )
            assert otp_resp.status_code == 200, otp_resp.text

        principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")

        # 3. Staff queue returns accurate organisations, purpose, event_type, ai_keyword, ai_summary
        queue_resp = await client.get(
            "/api/v1/staff/bookings?limit=50",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert queue_resp.status_code == 200, queue_resp.text
        items_by_title = {item["event_title"]: item for item in queue_resp.json()["items"]}

        robotics = items_by_title["South India Inter-Collegiate Robotics Finals"]
        assert robotics["organisation"] == "SJBIT IEEE Student Branch"
        assert robotics["organisation"] != "Rotary Club of Kengeri"
        assert robotics["event_type"] == "conference"
        assert robotics["purpose"]
        assert robotics["ai_keyword"] == "Robotics"
        assert robotics["ai_summary"] and len(robotics["ai_summary"]) <= 110

        rotary = items_by_title["Rotary Quarterly Executive Board Review"]
        assert rotary["organisation"] == "Rotary Club of Kengeri"

        cloud = items_by_title["Cloud Native Developer Workshop"]
        assert cloud["organisation"] == "CSE Research & Dev Forum"
        assert cloud["ai_keyword"] == "Cloud Workshop"

        badminton = items_by_title["Bengaluru District Badminton Open"]
        assert badminton["organisation"] == "Bengaluru District Sports Academy"
        assert badminton["ai_keyword"] == "Badminton"

        # 4. Creating a non-draft booking calls Groq adapter (<=2.5s) and uses billing_name over profile org
        stub_llm = _StubSummaryLLMAdapter(
            json.dumps(
                {
                    "keyword": "Quantum Sprint",
                    "summary": "140 engineers building quantum algorithms at CSC Seminar Hall for Kengeri Quantum Guild.",
                }
            )
        )
        fake_adapters.registry.llm = stub_llm
        renter_tok = await login_renter(client, "renter.org@example.com")
        csc_venue = (
            await db_session.execute(select(Booking.venue_id).limit(1))
        ).scalar_one_or_none()
        assert csc_venue is not None

        csc = (
            await db_session.execute(select(Venue).where(Venue.slug == "csc-seminar-hall"))
        ).scalar_one()

        s1, e1 = future_ist_slot(days_ahead=7, start_hour_ist=10, duration_hours=3)
        create_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(csc.id),
                "starts_at": s1.isoformat(),
                "ends_at": e1.isoformat(),
                "attendees": 110,
                "event_details": {
                    "title": "Quantum Computing Hackathon",
                    "billing_name": "Kengeri Quantum Guild",
                    "event_type": "seminar",
                    "purpose": "48-hour quantum algorithm sprint for campus researchers",
                },
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "ai-sum-1"},
        )
        assert create_resp.status_code == 201, create_resp.text
        assert stub_llm.calls >= 1
        created_ed = create_resp.json()["event_details"]
        assert created_ed["ai_keyword"] == "Quantum Sprint"
        assert len(created_ed["ai_summary"]) <= 110

        detail_resp = await client.get(
            f"/api/v1/staff/bookings/{create_resp.json()['id']}",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert detail_resp.status_code == 200
        detail_json = detail_resp.json()
        assert detail_json["organisation"] == "Kengeri Quantum Guild"
        assert detail_json["ai_keyword"] == "Quantum Sprint"
        assert detail_json["purpose"] == "48-hour quantum algorithm sprint for campus researchers"

        q_search = await client.get(
            "/api/v1/staff/bookings?q=Quantum+Guild",
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert q_search.status_code == 200
        assert any(it["id"] == create_resp.json()["id"] for it in q_search.json()["items"])
        assert q_search.json()["items"][0]["organisation"] == "Kengeri Quantum Guild"

        # 5. Slow LLM timeout (>2.2s) falls back cleanly on submit_booking within 2.5s
        fake_adapters.registry.llm = _StubSummaryLLMAdapter("slow", delay_seconds=3.0)
        s2, e2 = future_ist_slot(days_ahead=11, start_hour_ist=10, duration_hours=2)
        draft_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(csc.id),
                "starts_at": s2.isoformat(),
                "ends_at": e2.isoformat(),
                "attendees": 60,
                "save_as_draft": True,
                "event_details": {
                    "title": "Embedded Firmware Bootcamp",
                    "event_type": "seminar",
                    "purpose": "Microcontroller RTOS lab for 60 students",
                },
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "ai-sum-draft"},
        )
        assert draft_resp.status_code == 201
        sub_resp = await client.post(
            f"/api/v1/bookings/{draft_resp.json()['id']}/submit",
            headers={"Authorization": f"Bearer {renter_tok}"},
        )
        assert sub_resp.status_code == 200, sub_resp.text
        sub_ed = sub_resp.json()["event_details"]
        assert sub_ed["ai_keyword"] == "Embedded"
        assert 10 <= len(sub_ed["ai_summary"]) <= 110
        fake_adapters.registry.llm = NoneLLMAdapter()


async def test_hod_directory_and_role_based_venue_sms_routing_matrix(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    main_aud = await seed_venue_with_rates(
        seeded_db,
        slug="main-auditorium",
        name="Main Auditorium",
        capacity=1000,
        booking_mode=BookingMode.REQUEST,
    )
    main_aud.hod_phone = "+919845099001"  # Must still be ignored for campus-wide venues!
    gallery = await seed_venue_with_rates(
        seeded_db, slug="sjbit-gallery", name="SJBIT Gallery", capacity=150
    )
    open_ground = await seed_venue_with_rates(
        seeded_db, slug="open-ground", name="Open Ground", capacity=2000
    )
    stadium = await seed_venue_with_rates(
        seeded_db, slug="indoor-stadium", name="Indoor Stadium", capacity=800
    )
    board_room = await seed_venue_with_rates(
        seeded_db, slug="board-room", name="Board Room", capacity=24, booking_mode=BookingMode.INSTANT
    )
    csc_hall = await seed_venue_with_rates(
        seeded_db, slug="csc-seminar-hall", name="CSC Seminar Hall", capacity=120
    )
    ise_hall = await seed_venue_with_rates(
        seeded_db, slug="ise-seminar-hall", name="ISE Seminar Hall", capacity=120
    )
    dept_hall = await seed_venue_with_rates(
        seeded_db,
        slug="dept-seminar-hall",
        name="Department Seminar Hall",
        capacity=60,
        booking_mode=BookingMode.INSTANT,
    )
    _coord, coord_tok = await create_coordinator_with_token(seeded_db, allowed_venue=csc_hall)
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        super_tok = await login_staff(client, "super@sjbit.edu.in", "SjbSuper@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.edu.in", "SjbFinance@2026!")
        renter_tok = await login_renter(client)

        # 1. Permission check: Super Admin ONLY (ROLES_MANAGE); Coordinator, Finance, Principal, Renter 403
        for denied_tok in (coord_tok, finance_tok, principal_tok, renter_tok):
            assert (
                await client.get(
                    "/api/v1/staff/notifications/hod-directory",
                    headers={"Authorization": f"Bearer {denied_tok}"},
                )
            ).status_code == 403
            assert (
                await client.put(
                    "/api/v1/staff/notifications/hod-directory",
                    json={"venues": []},
                    headers={"Authorization": f"Bearer {denied_tok}"},
                )
            ).status_code == 403

        # 2. Configure multi-number Principal + Management phones & Department HODs (with overlap +919845010002)
        upd_resp = await client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={
                "principal_phones": ["9845010001", "+919845010002"],
                "management_phones": ["9845020001", "+919845010002"],
                "department_hods": [
                    {
                        "department_code": "CSE",
                        "hod_name": "Dr. CSE Head",
                        "hod_phone": "9845030001",
                        "hod_email": "hod.cse@sjbit.edu.in",
                    },
                    {
                        "department_code": "ISE",
                        "hod_name": "Dr. ISE Head",
                        "hod_phone": "9845030002",
                        "hod_email": "hod.ise@sjbit.edu.in",
                    },
                    {
                        "department_code": "DEPT_SEMINAR",
                        "hod_name": "Dr. Dept Seminar Head",
                        "hod_phone": "9845030003",
                        "hod_email": "hod.dept@sjbit.edu.in",
                    },
                ],
                "venues": [],
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert upd_resp.status_code == 200, upd_resp.text
        dir_body = upd_resp.json()
        assert dir_body["principal_phone"] == "+919845010001"
        assert dir_body["admin_office_phone"] == "+919845020001"
        assert dir_body["principal_phones"] == ["+919845010001", "+919845010002"]
        assert dir_body["management_phones"] == ["+919845020001", "+919845010002"]

        summary_by_slug = {
            row["venue_slug"]: row
            for row in dir_body["routing_summary"]
            if row["scope"] == "venue"
        }
        for campus_slug in ("main-auditorium", "sjbit-gallery", "open-ground", "indoor-stadium", "board-room"):
            assert summary_by_slug[campus_slug]["classification"] == "campus_wide"
            assert summary_by_slug[campus_slug]["hod_phones"] == []
        assert summary_by_slug["csc-seminar-hall"]["hod_phones"] == ["+919845030001"]
        assert summary_by_slug["ise-seminar-hall"]["hod_phones"] == ["+919845030002"]
        assert summary_by_slug["dept-seminar-hall"]["hod_phones"] == ["+919845030003"]

        payment_row = next(
            row for row in dir_body["routing_summary"] if row["scope"] == "payment_alerts"
        )
        assert payment_row["hod_phones"] == []
        assert set(payment_row["principal_phones"]) == {"+919845010001", "+919845010002"}
        assert set(payment_row["management_phones"]) == {"+919845020001", "+919845010002"}

        # 3. Verify resolve_venue_sms_targets directly for all campus-wide venues vs dept seminar halls
        for v in (main_aud, gallery, open_ground, stadium, board_room):
            targets = await resolve_venue_sms_targets(
                v,
                seeded_db,
                test_settings,
                event_type=NotificationEvent.BOOKING_REQUESTED,
                redis=redis_client,
            )
            assert [t.phone for t in targets] == ["+919845010001", "+919845010002", "+919845020001"]
            assert all(t.role != "hod" for t in targets)

        # 4. Book Main Auditorium -> Principal + Management ONLY (no duplicate on +919845010002, NO HOD)
        s1, e1 = future_ist_slot(days_ahead=7, start_hour_ist=10, duration_hours=3)
        aud_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(main_aud.id),
                "starts_at": s1.isoformat(),
                "ends_at": e1.isoformat(),
                "attendees": 600,
                "event_details": {"title": "Annual Convocation"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "route-aud-1"},
        )
        assert aud_resp.status_code == 201, aud_resp.text
        aud_id = uuid.UUID(aud_resp.json()["id"])
        aud_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == aud_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        aud_phones = [row.recipient for row in aud_sms]
        assert sorted(aud_phones) == ["+919845010001", "+919845010002", "+919845020001"]
        assert "+919845099001" not in aud_phones
        assert "+919845030001" not in aud_phones
        assert all(len(row.body) <= 160 for row in aud_sms)

        # 5. Book CSC Seminar Hall -> Principal + Management + CSE HOD only
        s2, e2 = future_ist_slot(days_ahead=8, start_hour_ist=10, duration_hours=3)
        csc_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(csc_hall.id),
                "starts_at": s2.isoformat(),
                "ends_at": e2.isoformat(),
                "attendees": 90,
                "event_details": {"title": "CSE Systems Symposium"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "route-csc-1"},
        )
        assert csc_resp.status_code == 201, csc_resp.text
        csc_id = uuid.UUID(csc_resp.json()["id"])
        csc_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == csc_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        csc_phones = [row.recipient for row in csc_sms]
        assert sorted(csc_phones) == [
            "+919845010001",
            "+919845010002",
            "+919845020001",
            "+919845030001",
        ]
        assert "+919845030002" not in csc_phones
        assert "+919845030003" not in csc_phones
        assert await redis_client.llen(SMS_FIFO_QUEUE_KEY) >= 4

        # 6. Book ISE Seminar Hall -> Principal + Management + ISE HOD only
        s3, e3 = future_ist_slot(days_ahead=9, start_hour_ist=10, duration_hours=3)
        ise_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(ise_hall.id),
                "starts_at": s3.isoformat(),
                "ends_at": e3.isoformat(),
                "attendees": 85,
                "event_details": {"title": "ISE Data Engineering Meet"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "route-ise-1"},
        )
        assert ise_resp.status_code == 201, ise_resp.text
        ise_id = uuid.UUID(ise_resp.json()["id"])
        ise_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == ise_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in ise_sms]) == [
            "+919845010001",
            "+919845010002",
            "+919845020001",
            "+919845030002",
        ]

        # 7. Book Department Seminar Hall (instant mode) -> Principal + Management + DEPT_SEMINAR HOD
        s4, e4 = future_ist_slot(days_ahead=10, start_hour_ist=10, duration_hours=2)
        dept_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(dept_hall.id),
                "starts_at": s4.isoformat(),
                "ends_at": e4.isoformat(),
                "attendees": 45,
                "event_details": {"title": "Dept Research Colloquium"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "route-dept-1"},
        )
        assert dept_resp.status_code == 201, dept_resp.text
        dept_id = uuid.UUID(dept_resp.json()["id"])
        dept_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == dept_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in dept_sms]) == [
            "+919845010001",
            "+919845010002",
            "+919845020001",
            "+919845030003",
        ]

        # 8. Internal booking on CSC Seminar Hall alerts Principal + Management + CSE HOD once each
        s5, e5 = future_ist_slot(days_ahead=12, start_hour_ist=14, duration_hours=2)
        int_resp = await client.post(
            "/api/v1/staff/bookings/internal",
            json={
                "venue_id": str(csc_hall.id),
                "starts_at": s5.isoformat(),
                "ends_at": e5.isoformat(),
                "title": "Internal CSE Faculty Conclave",
                "attendees": 50,
            },
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert int_resp.status_code == 201, int_resp.text
        int_id = uuid.UUID(int_resp.json()["id"])
        int_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == int_id,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.status != NotificationDeliveryStatus.SKIPPED.value,
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in int_sms]) == [
            "+919845010001",
            "+919845010002",
            "+919845020001",
            "+919845030001",
        ]


async def test_payment_refund_deposit_and_override_alerts_exclude_hods_strictly(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    csc_hall = await seed_venue_with_rates(
        seeded_db, slug="csc-seminar-hall", name="CSC Seminar Hall", capacity=120
    )
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        super_tok = await login_staff(client, "super@sjbit.edu.in", "SjbSuper@2026!")
        principal_tok = await login_staff(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
        finance_tok = await login_staff(client, "finance@sjbit.edu.in", "SjbFinance@2026!")
        renter_tok = await login_renter(client, "renter.org@example.com")

        # Configure Principal, Management, AND CSE HOD on CSC Seminar Hall
        dir_resp = await client.put(
            "/api/v1/staff/notifications/hod-directory",
            json={
                "principal_phones": ["+919845010001"],
                "management_phones": ["+919845020001"],
                "department_hods": [
                    {
                        "department_code": "CSE",
                        "hod_name": "Dr. CSE Head",
                        "hod_phone": "+919845030001",
                    }
                ],
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert dir_resp.status_code == 200

        # 1. Create and approve CSC Seminar Hall booking
        s1, e1 = future_ist_slot(days_ahead=14, start_hour_ist=10, duration_hours=3)
        b_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(csc_hall.id),
                "starts_at": s1.isoformat(),
                "ends_at": e1.isoformat(),
                "attendees": 90,
                "event_details": {
                    "title": "IEEE Robotics Colloquium",
                    "billing_name": "SJBIT IEEE Student Branch",
                },
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "pay-sms-1"},
        )
        assert b_resp.status_code == 201
        booking_id = uuid.UUID(b_resp.json()["id"])
        booking_ref = b_resp.json()["reference"]

        apv_resp = await client.post(
            f"/api/v1/staff/bookings/{booking_id}/decision",
            json={"action": "approve", "expected_version": 1},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert apv_resp.status_code == 200

        # Deliver delayed approval notification (which DOES go to CSE HOD too)
        undo_row = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.provider_message_id.like("undo:%"),
                )
            )
        ).scalar_one()
        tok_id = str(undo_row.provider_message_id).split("undo:", 1)[1]
        assert await run_deliver_delayed_notification(
            seeded_db, redis_client, fake_adapters.registry, tok_id
        )

        # 2. Payment order + failed webhook -> payment_failed SMS ONLY to Principal + Management (NOT HOD!)
        ord_resp = await client.post(
            "/api/v1/payments/orders",
            json={"booking_id": str(booking_id)},
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "pay-ord-1"},
        )
        assert ord_resp.status_code == 200, ord_resp.text
        order_id = ord_resp.json()["checkout"]["order_id"]

        fail_wh = {
            "event": "payment.failed",
            "event_id": f"evt_fail_{order_id}",
            "payload": {
                "payment": {
                    "entity": {
                        "id": f"pay_fail_{order_id}",
                        "order_id": order_id,
                        "error_description": "UPI bank timeout",
                    }
                }
            },
        }
        fail_raw = json.dumps(fail_wh).encode("utf-8")
        fail_sig = fake_adapters.payment.sign_webhook(fail_raw)
        fail_res = await client.post(
            "/api/v1/webhooks/razorpay",
            content=fail_raw,
            headers={"X-Razorpay-Signature": fail_sig},
        )
        assert fail_res.status_code == 200

        fail_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.PAYMENT_FAILED.value,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.user_id.is_(None),
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in fail_sms]) == ["+919845010001", "+919845020001"]
        assert "+919845030001" not in [row.recipient for row in fail_sms]
        assert all("Rs." in row.body and booking_ref in row.body and len(row.body) <= 160 for row in fail_sms)

        # 3. Payment captured via mock checkout -> payment_received SMS ONLY to Principal + Management (NOT HOD!)
        cap_res = await client.post(
            f"/api/v1/dev/mock-checkout/{order_id}/complete",
            json={"action": "upi_success"},
        )
        assert cap_res.status_code == 200, cap_res.text

        cap_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.PAYMENT_RECEIVED.value,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.user_id.is_(None),
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in cap_sms]) == ["+919845010001", "+919845020001"]
        assert "+919845030001" not in [row.recipient for row in cap_sms]
        for row in cap_sms:
            assert len(row.body) <= 160
            assert booking_ref in row.body
            assert "Rs." in row.body

        # 4. Refund issued -> refund_issued SMS ONLY to Principal + Management (NOT HOD!)
        pay_row = (
            await seeded_db.execute(select(Payment).where(Payment.booking_id == booking_id))
        ).scalar_one()
        ref_res = await client.post(
            f"/api/v1/staff/payments/{pay_row.id}/refund",
            json={"amount_paise": 100_000, "reason": "Partial fee adjustment"},
            headers={"Authorization": f"Bearer {finance_tok}"},
        )
        assert ref_res.status_code == 200, ref_res.text

        ref_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.REFUND_ISSUED.value,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.user_id.is_(None),
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in ref_sms]) == ["+919845010001", "+919845020001"]
        assert "+919845030001" not in [row.recipient for row in ref_sms]
        assert all("Rs.1,000" in row.body and booking_ref in row.body and len(row.body) <= 160 for row in ref_sms)

        # 5. Deposit released -> deposit_released SMS ONLY to Principal + Management (NOT HOD!)
        dep_row = (
            await seeded_db.execute(select(Deposit).where(Deposit.booking_id == booking_id))
        ).scalar_one()
        dep_res = await client.post(
            f"/api/v1/staff/deposits/{dep_row.id}/release",
            json={"deductions": [], "notes": "Clean hall return"},
            headers={"Authorization": f"Bearer {finance_tok}"},
        )
        assert dep_res.status_code == 200, dep_res.text

        dep_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == booking_id,
                    NotificationLog.event == NotificationEvent.DEPOSIT_RELEASED.value,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.user_id.is_(None),
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in dep_sms]) == ["+919845010001", "+919845020001"]
        assert "+919845030001" not in [row.recipient for row in dep_sms]
        assert all("Rs." in row.body and booking_ref in row.body and len(row.body) <= 160 for row in dep_sms)

        # 6. Override force_confirm -> payment_received SMS ONLY to Principal + Management (NOT HOD!)
        s2, e2 = future_ist_slot(days_ahead=15, start_hour_ist=10, duration_hours=3)
        b2_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(csc_hall.id),
                "starts_at": s2.isoformat(),
                "ends_at": e2.isoformat(),
                "attendees": 70,
                "event_details": {"title": "Offline DD Booking"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "pay-sms-2"},
        )
        assert b2_resp.status_code == 201
        b2_id = uuid.UUID(b2_resp.json()["id"])
        ov_res = await client.post(
            f"/api/v1/staff/bookings/{b2_id}/override",
            json={"action": "force_confirm", "reason": "Offline DD verified"},
            headers={"Authorization": f"Bearer {principal_tok}"},
        )
        assert ov_res.status_code == 200, ov_res.text
        ov_pay_sms = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.booking_id == b2_id,
                    NotificationLog.event == NotificationEvent.PAYMENT_RECEIVED.value,
                    NotificationLog.channel == NotificationChannel.SMS.value,
                    NotificationLog.user_id.is_(None),
                )
            )
        ).scalars().all()
        assert sorted([row.recipient for row in ov_pay_sms]) == ["+919845010001", "+919845020001"]
        assert "+919845030001" not in [row.recipient for row in ov_pay_sms]

    _ = (BookingStatus, timedelta, utc_now)
