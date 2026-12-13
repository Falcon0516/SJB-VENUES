"""Integration tests for pricing endpoints, CMS, forms, contact, blackouts, and full seed."""

from collections.abc import AsyncIterator
from datetime import datetime
from zoneinfo import ZoneInfo

import pytest
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.models.bookings import Block, Booking
from app.core.models.venues import Addon, Facility, Venue
from app.core.redis import get_redis
from app.main import create_app
from scripts.seed_bookings import run_seed_bookings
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
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    return str(verify.json()["access_token"])


async def test_pricing_api_quote_worked_example_and_config_endpoints(
    a02_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    aud = (await a02_client.get("/api/v1/venues/main-auditorium")).json()
    chairs = next(a for a in aud["addons"] if a["slug"] == "chairs")

    starts = datetime(2026, 12, 12, 9, 0, tzinfo=IST)  # Saturday 6 hours
    ends = datetime(2026, 12, 12, 15, 0, tzinfo=IST)
    quote_resp = await a02_client.post(
        "/api/v1/pricing/quote",
        json={
            "venue_id": aud["id"],
            "renter_category": "external_organisation",
            "starts_at": starts.isoformat(),
            "ends_at": ends.isoformat(),
            "addons": [{"addon_id": chairs["id"], "qty": 25}],
            "customer_state_code": "29",
        },
    )
    assert quote_resp.status_code == 200
    q = quote_resp.json()
    assert q["rental_paise"] == 3_000_000
    assert q["surcharges_paise"] == 450_000
    assert q["addons_paise"] == 62_500
    assert q["cleaning_paise"] == 200_000
    assert q["subtotal_paise"] == 3_712_500
    assert q["tax_paise"] == 668_250
    assert q["deposit_paise"] == 500_000
    assert q["total_paise"] == 4_880_800

    # Super Admin config endpoints + permission separation
    admin_tok = await _staff_token(a02_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    super_tok = await _staff_token(a02_client, "super@sjbit.edu.in", "SjbSuper@2026!")

    assert (
        await a02_client.get(
            "/api/v1/admin/pricing/tax", headers={"Authorization": f"Bearer {admin_tok}"}
        )
    ).status_code == 403

    preview = await a02_client.post(
        "/api/v1/admin/pricing/cancellation/preview",
        json={"booking_amount_paise": 4_000_000, "hours_before": 120},
        headers={"Authorization": f"Bearer {super_tok}"},
    )
    assert preview.status_code == 200
    assert preview.json()["refund_paise"] == 2_000_000

    # Validation: cancellation tiers missing 0 hours rejected
    bad_cancel = await a02_client.put(
        "/api/v1/admin/pricing/cancellation",
        json={"value": {"tiers": [{"min_hours_before": 24, "refund_percent": 50}]}},
        headers={"Authorization": f"Bearer {super_tok}"},
    )
    assert bad_cancel.status_code == 422

    # Rate card bulk PATCH + rules summary
    rc_list = (
        await a02_client.get(
            f"/api/v1/admin/pricing/rate-cards?venue_id={aud['id']}",
            headers={"Authorization": f"Bearer {admin_tok}"},
        )
    ).json()
    rc_id = rc_list[0]["id"]
    bulk = await a02_client.patch(
        "/api/v1/admin/pricing/rate-cards/bulk",
        json={"items": [{"id": rc_id, "hourly_paise": 700_000}]},
        headers={"Authorization": f"Bearer {admin_tok}"},
    )
    assert bulk.status_code == 200
    assert bulk.json()[0]["hourly_paise"] == 700_000

    rules = (
        await a02_client.get(
            "/api/v1/admin/pricing/rules", headers={"Authorization": f"Bearer {admin_tok}"}
        )
    ).json()
    assert len(rules) >= 1
    assert "summary" in rules[0]


async def test_cms_forms_contact_and_blackouts_lifecycle(
    a02_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    await run_seed_catalog(seeded_db)
    admin_tok = await _staff_token(a02_client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    headers = {"Authorization": f"Bearer {admin_tok}"}

    # 1. CMS public reads + internal key protection + cancellation policy live tier table
    assert (await a02_client.get("/api/v1/content/_entity:venue:abc")).status_code == 404
    cancel_doc = await a02_client.get("/api/v1/content/cancellation_policy")
    assert cancel_doc.status_code == 200
    assert cancel_doc.json()["live_cancellation_policy"] is not None

    # Draft -> preview -> publish -> cache invalidation -> restore
    draft = await a02_client.put(
        "/api/v1/admin/cms/terms/draft",
        json={"content": {"title": "Updated Terms", "body_html": "<p>Updated terms text.</p>"}},
        headers=headers,
    )
    assert draft.status_code == 200
    assert draft.json()["preview"]["content"]["title"] == "Updated Terms"
    # Public still serves v1
    assert (
        await a02_client.get("/api/v1/content/terms")
    ).json()["content"]["title"] != "Updated Terms"

    pub = await a02_client.post(
        "/api/v1/admin/cms/terms/publish",
        json={"confirmation_token": draft.json()["confirmation_token"]},
        headers=headers,
    )
    assert pub.status_code == 200
    assert pub.json()["version"] == 2
    assert (await a02_client.get("/api/v1/content/terms")).json()["content"]["title"] == "Updated Terms"

    restored = await a02_client.post(
        "/api/v1/admin/cms/terms/versions/1/restore", headers=headers
    )
    assert restored.status_code == 200
    assert (await a02_client.get("/api/v1/content/terms")).json()["content"]["title"].startswith(
        "SJB Institute"
    )

    # 2. Forms draft/publish/restore + discriminated union validation
    bad_form = await a02_client.put(
        "/api/v1/admin/forms/customiser/draft",
        json={
            "schema": {
                "title": "Bad",
                "fields": [{"type": "single_choice", "key": "k1", "label": "K1", "options": []}],
            }
        },
        headers=headers,
    )
    assert bad_form.status_code == 422

    cur_form = (await a02_client.get("/api/v1/forms/customiser")).json()
    new_schema = dict(cur_form["schema"])
    new_schema["title"] = "Plan your campus event"
    f_draft = await a02_client.put(
        "/api/v1/admin/forms/customiser/draft",
        json={"schema": new_schema},
        headers=headers,
    )
    assert f_draft.status_code == 200
    f_pub = await a02_client.post(
        "/api/v1/admin/forms/customiser/publish",
        json={"confirmation_token": f_draft.json()["confirmation_token"]},
        headers=headers,
    )
    assert f_pub.status_code == 200
    assert (await a02_client.get("/api/v1/forms/customiser")).json()["schema"]["title"] == "Plan your campus event"

    # 3. Contact, meeting slots, callback request, and blackouts
    contact = await a02_client.get("/api/v1/contact")
    assert contact.status_code == 200
    assert len(contact.json()["recurring_meeting_slots"]) >= 1

    cb = await a02_client.post(
        "/api/v1/contact/callback-request",
        json={
            "name": "Priya Nair",
            "phone": "+919845012345",
            "preferred_slot": "10:00 AM",
            "notes": "Need stage measurements",
        },
    )
    assert cb.status_code == 201
    assert cb.json()["meeting_link"] is not None

    aud = (await a02_client.get("/api/v1/venues/main-auditorium")).json()
    blk = await a02_client.post(
        "/api/v1/admin/blackouts",
        json={
            "date": "2027-01-26",
            "title": "Republic Day Holiday",
            "venue_ids": [aud["id"]],
        },
        headers=headers,
    )
    assert blk.status_code == 201

    avail = await a02_client.get(
        f"/api/v1/venues/{aud['id']}/availability?from=2027-01-26&to=2027-01-26&granularity=hour"
    )
    assert avail.status_code == 200
    avail_json = avail.json()
    assert avail_json["days"][0]["date"] == "2027-01-26"
    assert avail_json["days"][0]["status"] == "blackout"
    assert len(avail_json["days"][0]["booked_ranges"]) >= 1
    assert all(slot["status"] == "blackout" for slot in avail_json["days"][0]["hourly_slots"])


async def test_catalog_and_demo_bookings_seed_idempotent(seeded_db: AsyncSession) -> None:
    await run_seed_catalog(seeded_db)
    await run_seed_bookings(seeded_db)
    # Re-run both seeds to confirm full idempotency without conflicts or duplicate rows
    await run_seed_catalog(seeded_db)
    stats2 = await run_seed_bookings(seeded_db)
    assert stats2["created_bookings"] == 0

    venue_cnt = (await seeded_db.execute(select(func.count(Venue.id)))).scalar_one()
    fac_cnt = (await seeded_db.execute(select(func.count(Facility.id)))).scalar_one()
    addon_cnt = (await seeded_db.execute(select(func.count(Addon.id)))).scalar_one()
    booking_cnt = (await seeded_db.execute(select(func.count(Booking.id)))).scalar_one()
    block_cnt = (await seeded_db.execute(select(func.count(Block.id)))).scalar_one()

    assert venue_cnt == 6
    assert fac_cnt == 12
    assert addon_cnt == 12
    assert booking_cnt == 13
    assert block_cnt >= 2
