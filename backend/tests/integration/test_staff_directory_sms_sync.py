"""Integration tests for Super Admin staff CRUD & live SMS Notification Center routing sync."""

from collections.abc import AsyncIterator

from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import BookingMode, NotificationEvent
from app.core.models.venues import Venue
from app.core.redis import get_redis
from app.main import create_app
from app.modules.notifications.hod_resolver import (
    list_all_hod_targets_from_db,
    resolve_effective_venue_hod_target,
    resolve_venue_sms_targets,
)
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import login_staff, seed_venue_with_rates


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


async def test_super_admin_staff_crud_and_sms_routing_sync(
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
    cse_hall = await seed_venue_with_rates(
        seeded_db,
        slug="csc-seminar-hall",
        name="CSE Seminar Hall",
        capacity=120,
        booking_mode=BookingMode.REQUEST,
    )
    ise_hall = await seed_venue_with_rates(
        seeded_db,
        slug="ise-seminar-hall",
        name="ISE Seminar Hall",
        capacity=120,
        booking_mode=BookingMode.REQUEST,
    )
    mech_hall = await seed_venue_with_rates(
        seeded_db,
        slug="mech-seminar-hall",
        name="Mechanical Seminar Hall",
        capacity=100,
        booking_mode=BookingMode.REQUEST,
    )
    await seeded_db.commit()

    async with await _make_client(seeded_db, redis_client, test_settings, fake_adapters) as client:
        super_tok = await login_staff(client, "super@sjbit.edu.in", "SjbSuper@2026!")
        headers = {"Authorization": f"Bearer {super_tok}"}

        # 1. List existing staff accounts
        list_resp = await client.get("/api/v1/admin/users?role_type=staff", headers=headers)
        assert list_resp.status_code == 200, list_resp.text
        staff_items = list_resp.json()["items"]
        principal_row = next(u for u in staff_items if u["email"] == "principal@sjbit.edu.in")

        # 2. Edit Principal name, designation, and phone -> syncs SMS routing
        upd_principal = await client.patch(
            f"/api/v1/admin/users/{principal_row['id']}",
            json={
                "name": "Dr. Mahendra Prashanth",
                "designation": "Principal",
                "phone": "9845099001",
                "sms_routing_roles": ["principal"],
            },
            headers=headers,
        )
        assert upd_principal.status_code == 200, upd_principal.text
        assert upd_principal.json()["phone"] == "+919845099001"
        assert upd_principal.json()["name"] == "Dr. Mahendra Prashanth"

        # 3. Replace Principal phone -> old number must NOT stay in routing!
        upd_principal_2 = await client.patch(
            f"/api/v1/admin/users/{principal_row['id']}",
            json={"phone": "9845099002"},
            headers=headers,
        )
        assert upd_principal_2.status_code == 200
        assert upd_principal_2.json()["phone"] == "+919845099002"

        # 4. Add Management, CSE HOD, ISE HOD, Mechanical HOD via POST /admin/users
        mgmt_resp = await client.post(
            "/api/v1/admin/users",
            json={
                "name": "BGS Management Office",
                "designation": "College Management",
                "email": "mgmt.sms@sjbit.edu.in",
                "phone": "9845088001",
                "department_code": "ADMIN",
                "staff_role": "administration",
                "sms_routing_roles": ["management"],
            },
            headers=headers,
        )
        assert mgmt_resp.status_code == 201, mgmt_resp.text

        cse_resp = await client.post(
            "/api/v1/admin/users",
            json={
                "name": "Dr. Kavitha S.",
                "designation": "CSE HOD",
                "email": "hod.cse.live@sjbit.edu.in",
                "phone": "9845077001",
                "department_code": "CSE",
                "staff_role": "venue_coordinator",
                "sms_routing_roles": ["hod"],
            },
            headers=headers,
        )
        assert cse_resp.status_code == 201, cse_resp.text
        cse_id = cse_resp.json()["id"]

        ise_resp = await client.post(
            "/api/v1/admin/users",
            json={
                "name": "Dr. Raghavendra M.",
                "designation": "ISE HOD",
                "email": "hod.ise.live@sjbit.edu.in",
                "phone": "9845066001",
                "department_code": "ISE",
                "staff_role": "venue_coordinator",
                "sms_routing_roles": ["hod"],
            },
            headers=headers,
        )
        assert ise_resp.status_code == 201, ise_resp.text

        mech_resp = await client.post(
            "/api/v1/admin/users",
            json={
                "name": "Dr. Venkatesh N.",
                "designation": "Mechanical HOD",
                "email": "hod.mech.live@sjbit.edu.in",
                "phone": "9845055001",
                "department_code": "MECH",
                "staff_role": "venue_coordinator",
                "sms_routing_roles": ["hod"],
            },
            headers=headers,
        )
        assert mech_resp.status_code == 201, mech_resp.text

        # Duplicate phone must fail cleanly with 409 CONFLICT
        dup_resp = await client.post(
            "/api/v1/admin/users",
            json={
                "name": "Duplicate Test",
                "phone": "9845055001",
                "staff_role": "venue_coordinator",
            },
            headers=headers,
        )
        assert dup_resp.status_code == 409

        # Refresh venues from DB
        main_aud = (await seeded_db.execute(select(Venue).where(Venue.id == main_aud.id))).scalar_one()
        cse_hall = (await seeded_db.execute(select(Venue).where(Venue.id == cse_hall.id))).scalar_one()
        ise_hall = (await seeded_db.execute(select(Venue).where(Venue.id == ise_hall.id))).scalar_one()
        mech_hall = (await seeded_db.execute(select(Venue).where(Venue.id == mech_hall.id))).scalar_one()

        # Verify Main Auditorium -> Principal + Management ONLY (no HOD, no stale Principal phone)
        aud_targets = await resolve_venue_sms_targets(
            main_aud, seeded_db, test_settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis_client
        )
        aud_phones = {t.phone for t in aud_targets}
        assert aud_phones == {"+919845099002", "+919845088001"}
        assert "+919845099001" not in aud_phones

        # Verify CSE Seminar Hall -> Principal + Management + CSE HOD
        cse_targets = await resolve_venue_sms_targets(
            cse_hall, seeded_db, test_settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis_client
        )
        assert {t.phone for t in cse_targets} == {"+919845099002", "+919845088001", "+919845077001"}
        assert cse_hall.hod_phone == "+919845077001"

        # Verify ISE Seminar Hall -> Principal + Management + ISE HOD
        ise_targets = await resolve_venue_sms_targets(
            ise_hall, seeded_db, test_settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis_client
        )
        assert {t.phone for t in ise_targets} == {"+919845099002", "+919845088001", "+919845066001"}

        # Verify Mechanical Seminar Hall -> Principal + Management + Mechanical HOD
        mech_targets = await resolve_venue_sms_targets(
            mech_hall, seeded_db, test_settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis_client
        )
        assert {t.phone for t in mech_targets} == {"+919845099002", "+919845088001", "+919845055001"}

        # Verify Payment events STRICTLY exclude HODs even on CSE Seminar Hall
        pay_targets = await resolve_venue_sms_targets(
            cse_hall, seeded_db, test_settings, event_type=NotificationEvent.PAYMENT_RECEIVED, redis=redis_client
        )
        assert {t.phone for t in pay_targets} == {"+919845099002", "+919845088001"}

        # Verify broadcast helpers see live updated HOD numbers
        all_hods = await list_all_hod_targets_from_db(seeded_db, redis_client, test_settings)
        assert {"+919845077001", "+919845066001", "+919845055001"}.issubset({h.phone for h in all_hods})
        eff_ise = await resolve_effective_venue_hod_target(ise_hall, seeded_db, redis_client, test_settings)
        assert eff_ise is not None and eff_ise.phone == "+919845066001"

        # Blocking CSE HOD removes their phone from active SMS routing immediately
        block_resp = await client.patch(
            f"/api/v1/admin/users/{cse_id}",
            json={"is_blocked": True, "block_reason": "On sabbatical"},
            headers=headers,
        )
        assert block_resp.status_code == 200
        cse_after_block = await resolve_venue_sms_targets(
            cse_hall, seeded_db, test_settings, event_type=NotificationEvent.BOOKING_REQUESTED, redis=redis_client
        )
        assert "+919845077001" not in {t.phone for t in cse_after_block}
