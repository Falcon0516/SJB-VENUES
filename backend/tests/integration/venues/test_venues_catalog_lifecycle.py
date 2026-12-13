"""Integration tests for venues, catalog, draft/preview/publish/restore, booking-mode, reviews, and RBAC."""

import io
import uuid
from collections.abc import AsyncIterator
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import BookingStatus, ErrorCode
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.venues import ApprovalPolicy
from app.core.redis import get_redis
from app.core.time import build_pg_tstzrange
from app.main import create_app
from app.modules.catalog.service import check_addon_stock
from scripts.seed_catalog import run_seed_catalog
from tests.conftest import FakeAdapterBundle

IST = ZoneInfo("Asia/Kolkata")


@pytest.fixture
async def a02_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncIterator[AsyncClient]:
    app = create_app(test_settings)

    async def _db() -> AsyncIterator[AsyncSession]:
        yield seeded_db

    async def _redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _db
    app.dependency_overrides[get_redis] = _redis
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver") as c:
        yield c


async def _staff_token(client: AsyncClient, email: str, password: str) -> str:
    login = await client.post(
        "/api/v1/staff/auth/login", json={"email": email, "password": password}
    )
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return str(verify.json()["access_token"])


async def _renter_token(client: AsyncClient, email: str = "renter.org@example.com") -> str:
    resp = await client.post(
        "/api/v1/auth/login", json={"identifier": email, "password": "SjbRenter@2026!"}
    )
    assert resp.status_code == 200
    return str(resp.json()["access_token"])


def _fixture_webp(width: int = 1400, height: int = 900) -> bytes:
    img = Image.new("RGB", (width, height), (15, 34, 56))
    buf = io.BytesIO()
    img.save(buf, format="WEBP", quality=80)
    return buf.getvalue()


async def test_full_admin_api_venue_creation_draft_preview_publish_restore_and_cache(
    a02_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
    test_settings: Settings,
) -> None:
    admin_tok = await _staff_token(a02_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    super_tok = await _staff_token(a02_client, "super@sjbit.edu.in", "SjbSuper@2026!")
    headers = {"Authorization": f"Bearer {admin_tok}"}

    policy = (
        await seeded_db.execute(
            select(ApprovalPolicy).where(ApprovalPolicy.name == "Standard (either can approve)")
        )
    ).scalar_one()

    # 1. Create facility & add-on
    fac_resp = await a02_client.post(
        "/api/v1/admin/facilities",
        json={
            "name": "Acoustic Panels",
            "icon": '<svg viewBox="0 0 24 24"><script>bad()</script><path d="M4 4h16v16H4z"/></svg>',
            "sort_order": 1,
        },
        headers=headers,
    )
    assert fac_resp.status_code == 201
    assert "<script>" not in fac_resp.json()["icon"]
    fac_id = fac_resp.json()["id"]

    addon_resp = await a02_client.post(
        "/api/v1/admin/addons",
        json={
            "name": "Wireless Mic Kit",
            "unit": "event",
            "price_paise": 50_000,
            "min_qty": 1,
            "max_qty": 5,
            "stock": 4,
        },
        headers=headers,
    )
    assert addon_resp.status_code == 201
    addon_id = addon_resp.json()["id"]

    # 2. Create venue as draft (publish_immediately=False) -> hidden from public list
    v_resp = await a02_client.post(
        "/api/v1/admin/venues",
        json={
            "name": "Atrium Lecture Theatre",
            "category": "seminar_hall",
            "description": "<p>Bright theatre</p><script>xss()</script>",
            "capacity": 180,
            "location_text": "Block C, SJBIT",
            "booking_mode": "request",
            "approval_policy_id": str(policy.id),
            "cleaning_fee_paise": 50_000,
            "seating_layouts": {"theatre": 180, "classroom": 110},
            "publish_immediately": False,
        },
        headers=headers,
    )
    assert v_resp.status_code == 201
    venue_id = v_resp.json()["id"]
    slug = v_resp.json()["slug"]
    assert "<script>" not in v_resp.json()["description"]

    # Not yet published -> public GET returns 404
    pub_before = await a02_client.get(f"/api/v1/venues/{slug}")
    assert pub_before.status_code == 404

    # 3. Assign facility, add-on, rate card, and upload media
    assert (
        await a02_client.put(
            f"/api/v1/admin/venues/{venue_id}/facilities",
            json={"items": [{"facility_id": fac_id, "notes": "Full wall"}]},
            headers=headers,
        )
    ).status_code == 200
    assert (
        await a02_client.put(
            f"/api/v1/admin/venues/{venue_id}/addons",
            json={"items": [{"addon_id": addon_id, "price_override_paise": 45_000}]},
            headers=headers,
        )
    ).status_code == 200
    assert (
        await a02_client.post(
            "/api/v1/admin/pricing/rate-cards",
            json={
                "venue_id": venue_id,
                "renter_category": "external_organisation",
                "hourly_paise": 200_000,
                "half_day_paise": 800_000,
                "full_day_paise": 1_400_000,
                "half_day_hours": 5,
                "full_day_hours": 10,
            },
            headers=headers,
        )
    ).status_code == 201

    presign = await a02_client.post(
        "/api/v1/admin/media/presign",
        json={"filename": "theatre.webp", "mime": "image/webp", "size_bytes": 50000},
        headers=headers,
    )
    assert presign.status_code == 200
    skey = presign.json()["storage_key"]
    await fake_adapters.storage.put_bytes(
        bucket=test_settings.s3_bucket,
        key=skey,
        data=_fixture_webp(1400, 900),
        content_type="image/webp",
    )
    media_done = await a02_client.post(
        f"/api/v1/admin/venues/{venue_id}/media",
        json={"storage_key": skey, "kind": "photo", "is_cover": True, "process_sync": True},
        headers=headers,
    )
    assert media_done.status_code == 201
    assert media_done.json()["status"] == "ready"
    assert set(media_done.json()["url_variants"]).issuperset({"thumb", "card", "hero", "full"})

    # 4. Preview & publish v1
    prev1 = await a02_client.get(f"/api/v1/admin/venues/{venue_id}/preview", headers=headers)
    assert prev1.status_code == 200
    tok1 = prev1.json()["confirmation_token"]

    # Missing token rejected
    bad_pub = await a02_client.post(
        f"/api/v1/admin/venues/{venue_id}/publish",
        json={"confirmation_token": "0" * 32},
        headers=headers,
    )
    assert bad_pub.status_code == 409
    assert bad_pub.json()["code"] == ErrorCode.VERSION_CONFLICT

    pub1 = await a02_client.post(
        f"/api/v1/admin/venues/{venue_id}/publish",
        json={"confirmation_token": tok1, "change_note": "Initial launch"},
        headers=headers,
    )
    assert pub1.status_code == 200
    assert pub1.json()["version"] == 1

    # Public read now succeeds & warms cache
    pub_get1 = await a02_client.get(f"/api/v1/venues/{slug}")
    assert pub_get1.status_code == 200
    assert pub_get1.json()["name"] == "Atrium Lecture Theatre"
    assert pub_get1.json()["addons"][0]["price_paise"] == 45_000
    assert pub_get1.json()["starting_price_paise"] == 200_000

    # 5. Save draft v2 -> public read STILL shows v1, preview shows v2!
    draft2 = await a02_client.put(
        f"/api/v1/admin/venues/{venue_id}/draft",
        json={"name": "Atrium Lecture Theatre (Updated)", "capacity": 220},
        headers=headers,
    )
    assert draft2.status_code == 200
    assert draft2.json()["preview"]["name"] == "Atrium Lecture Theatre (Updated)"
    assert (await a02_client.get(f"/api/v1/venues/{slug}")).json()["name"] == "Atrium Lecture Theatre"

    pub2 = await a02_client.post(
        f"/api/v1/admin/venues/{venue_id}/publish",
        json={"confirmation_token": draft2.json()["confirmation_token"]},
        headers=headers,
    )
    assert pub2.status_code == 200
    assert pub2.json()["version"] == 2

    # Public read immediately sees v2 (cache invalidated!)
    assert (await a02_client.get(f"/api/v1/venues/{slug}")).json()["name"] == "Atrium Lecture Theatre (Updated)"

    # 6. Versions list & restore v1 -> public read immediately reverts to v1
    versions = await a02_client.get(f"/api/v1/admin/venues/{venue_id}/versions", headers=headers)
    assert versions.status_code == 200
    assert [v["version"] for v in versions.json()] == [2, 1]

    restored = await a02_client.post(
        f"/api/v1/admin/venues/{venue_id}/versions/1/restore", headers=headers
    )
    assert restored.status_code == 200
    assert restored.json()["version"] == 3
    assert (await a02_client.get(f"/api/v1/venues/{slug}")).json()["name"] == "Atrium Lecture Theatre"

    # 7. Booking mode toggle & permission check
    mode_res = await a02_client.patch(
        f"/api/v1/admin/venues/{venue_id}/booking-mode",
        json={"mode": "instant"},
        headers=headers,
    )
    assert mode_res.status_code == 200
    assert mode_res.json()["booking_mode"] == "instant"
    assert (await a02_client.get(f"/api/v1/venues/{slug}")).json()["booking_mode"] == "instant"

    # Request mode without policy -> 422
    bad_mode = await a02_client.patch(
        f"/api/v1/admin/venues/{venue_id}/booking-mode",
        json={"mode": "request"},
        headers=headers,
    )
    assert bad_mode.status_code == 422

    # Override permission check: administration gets 403 on deposit_override, super_admin gets 200
    forbidden_ovr = await a02_client.patch(
        f"/api/v1/admin/venues/{venue_id}",
        json={"deposit_override": {"enabled": True, "mode": "fixed", "fixed_paise": 300_000}},
        headers=headers,
    )
    assert forbidden_ovr.status_code == 403

    super_ovr = await a02_client.patch(
        f"/api/v1/admin/venues/{venue_id}",
        json={"deposit_override": {"enabled": True, "mode": "fixed", "fixed_paise": 300_000}},
        headers={"Authorization": f"Bearer {super_tok}"},
    )
    assert super_ovr.status_code == 200

    # 8. Safe delete when unreferenced -> DELETED
    del_venue = await a02_client.delete(f"/api/v1/admin/venues/{venue_id}", headers=headers)
    assert del_venue.status_code == 200
    assert del_venue.json()["status"] == "DELETED"


async def test_archive_vs_delete_and_time_aware_addon_stock(
    a02_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    admin_tok = await _staff_token(a02_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    headers = {"Authorization": f"Bearer {admin_tok}"}

    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    venues_list = (await a02_client.get("/api/v1/venues")).json()["items"]
    assert len(venues_list) == 6
    target_venue_id = uuid.UUID(venues_list[0]["id"])

    # Create a limited-stock addon and link to a booking
    addon_resp = await a02_client.post(
        "/api/v1/admin/addons",
        json={"name": "Limited Stage Rig", "unit": "event", "price_paise": 100_000, "stock": 3},
        headers=headers,
    )
    addon_id = uuid.UUID(addon_resp.json()["id"])

    s1 = datetime(2026, 12, 20, 9, 0, tzinfo=IST)
    e1 = datetime(2026, 12, 20, 13, 0, tzinfo=IST)
    bk = Booking(
        user_id=renter.id,
        venue_id=target_venue_id,
        renter_type="external_organisation",
        starts_at=s1,
        ends_at=e1,
        buffer_minutes=30,
        blocked_during=build_pg_tstzrange(s1, e1, 30),
        status=BookingStatus.CONFIRMED.value,
        total_paise=100_000,
    )
    seeded_db.add(bk)
    await seeded_db.flush()
    seeded_db.add(
        BookingAddon(
            booking_id=bk.id,
            addon_id=addon_id,
            addon_name_snapshot="Limited Stage Rig",
            unit="event",
            qty=2,
            unit_price_paise=100_000,
            total_paise=200_000,
        )
    )
    await seeded_db.commit()

    # Time-aware stock check: overlapping slot only has 1 left -> requesting 2 raises ADDON_STOCK
    with pytest.raises(Exception) as exc_info:
        await check_addon_stock(
            seeded_db,
            venue_id=target_venue_id,
            starts_at=s1 + timedelta(hours=1),
            ends_at=e1 + timedelta(hours=1),
            requested=[(addon_id, 2)],
        )
    assert getattr(exc_info.value, "code", None) == ErrorCode.ADDON_STOCK

    # Non-overlapping slot still has full stock (3)
    verified = await check_addon_stock(
        seeded_db,
        venue_id=target_venue_id,
        starts_at=s1 + timedelta(days=1),
        ends_at=e1 + timedelta(days=1),
        requested=[(addon_id, 3)],
    )
    assert addon_id in verified

    # Deleting referenced add-on and referenced venue -> ARCHIVED with count >= 1!
    arch_addon = await a02_client.delete(f"/api/v1/admin/addons/{addon_id}", headers=headers)
    assert arch_addon.status_code == 200
    assert arch_addon.json()["status"] == "ARCHIVED"
    assert arch_addon.json()["reference_count"] >= 1

    arch_venue = await a02_client.delete(
        f"/api/v1/admin/venues/{target_venue_id}", headers=headers
    )
    assert arch_venue.status_code == 200
    assert arch_venue.json()["status"] == "ARCHIVED"
    assert arch_venue.json()["reference_count"] >= 1


async def test_public_search_filters_reviews_favourites_and_coordinator_rbac(
    a02_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)

    # Search with pg_trgm / filters
    res = await a02_client.get("/api/v1/venues?capacity=500&q=Auditrium&sort=capacity_desc")
    assert res.status_code == 200
    items = res.json()["items"]
    assert any(v["slug"] == "main-auditorium" for v in items)

    # Filter by date returns availability_hint
    date_res = await a02_client.get("/api/v1/venues?date=2026-12-15&facilities=air-conditioning")
    assert date_res.status_code == 200
    assert all(v["availability_hint"] is not None for v in date_res.json()["items"])

    # Renter review + favourites flow
    renter_tok = await _renter_token(a02_client)
    renter_headers = {"Authorization": f"Bearer {renter_tok}"}
    renter = (
        await seeded_db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    aud = next(v for v in items if v["slug"] == "main-auditorium")

    # Add & remove favourite
    assert (
        await a02_client.post(f"/api/v1/me/favourites/{aud['id']}", headers=renter_headers)
    ).status_code == 200
    assert len((await a02_client.get("/api/v1/me/favourites", headers=renter_headers)).json()) == 1
    assert (
        await a02_client.delete(f"/api/v1/me/favourites/{aud['id']}", headers=renter_headers)
    ).status_code == 200

    # Review allowed only for completed bookings
    s1 = datetime(2026, 12, 1, 9, 0, tzinfo=IST)
    e1 = datetime(2026, 12, 1, 12, 0, tzinfo=IST)
    bk_completed = Booking(
        user_id=renter.id,
        venue_id=uuid.UUID(aud["id"]),
        renter_type="external_organisation",
        starts_at=s1,
        ends_at=e1,
        buffer_minutes=30,
        blocked_during=build_pg_tstzrange(s1, e1, 30),
        status=BookingStatus.COMPLETED.value,
        total_paise=500_000,
    )
    seeded_db.add(bk_completed)
    await seeded_db.commit()

    rev_resp = await a02_client.post(
        f"/api/v1/bookings/{bk_completed.id}/review",
        json={"rating": 5, "comment": "Superb sound and stage!"},
        headers=renter_headers,
    )
    assert rev_resp.status_code == 201
    rev_list = await a02_client.get("/api/v1/venues/main-auditorium/reviews")
    assert rev_list.status_code == 200
    assert rev_list.json()["rating_avg"] == 5.0

    # Coordinator venue-scope RBAC & Finance 403 across admin venue/catalog routes
    coord_tok = await _staff_token(a02_client, "coordinator@sjbit.edu.in", "SjbCoord@2026!")
    coord_venues = await a02_client.get(
        "/api/v1/admin/venues", headers={"Authorization": f"Bearer {coord_tok}"}
    )
    assert coord_venues.status_code == 200
    assert [v["slug"] for v in coord_venues.json()] == ["csc-seminar-hall"]
    assert (
        await a02_client.get(
            f"/api/v1/admin/venues/{aud['id']}",
            headers={"Authorization": f"Bearer {coord_tok}"},
        )
    ).status_code == 403

    fin_tok = await _staff_token(a02_client, "finance@sjbit.edu.in", "SjbFinance@2026!")
    for path in ("/api/v1/admin/venues", "/api/v1/admin/facilities", "/api/v1/admin/addons"):
        assert (
            await a02_client.get(path, headers={"Authorization": f"Bearer {fin_tok}"})
        ).status_code == 403
