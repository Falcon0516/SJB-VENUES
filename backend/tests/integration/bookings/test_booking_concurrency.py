"""Mandatory 50-parallel booking concurrency integration test against Postgres GiST exclusion constraint."""

import asyncio
import uuid
from collections.abc import AsyncIterator

from httpx import ASGITransport, AsyncClient
from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.adapters.registry import get_adapters
from app.core.config import get_settings
from app.core.database import get_db
from app.core.enums import ErrorCode
from app.core.models.bookings import Booking
from app.core.models.venues import Addon, Venue
from app.core.redis import get_redis
from app.core.seed import run_seed_min
from app.main import create_app
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    future_ist_slot,
    login_renter,
    mount_a03_routers,
    seed_addon_for_venue,
    seed_venue_with_rates,
)


async def test_50_parallel_bookings_for_same_slot_yields_exactly_one_success(
    test_db_url: str,
    migrated_db: str,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    """Send 50 simultaneous POST /bookings for the same slot; Postgres exclusion constraint guarantees 1 winner."""
    _ = migrated_db
    engine = create_async_engine(
        test_db_url,
        pool_size=60,
        max_overflow=20,
        pool_pre_ping=True,
    )
    session_factory = async_sessionmaker(bind=engine, class_=AsyncSession, expire_on_commit=False)

    venue_id: uuid.UUID | None = None
    addon_id: uuid.UUID | None = None
    try:
        async with session_factory() as setup_db:
            await run_seed_min(setup_db)
            tag = uuid.uuid4().hex[:8]
            venue = await seed_venue_with_rates(
                setup_db,
                slug=f"conc-hall-{tag}",
                name=f"Concurrency Hall {tag}",
                capacity=200,
            )
            addon = await seed_addon_for_venue(
                setup_db,
                venue=venue,
                slug=f"conc-mic-{tag}",
                name="Concurrency Mic",
                stock=20,
            )
            venue_id = venue.id
            addon_id = addon.id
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

        s_at, e_at = future_ist_slot(days_ahead=14, start_hour_ist=10, duration_hours=3)
        payload = {
            "venue_id": str(venue_id),
            "starts_at": s_at.isoformat(),
            "ends_at": e_at.isoformat(),
            "attendees": 50,
            "addons": [{"addon_id": str(addon_id), "qty": 5}],
            "event_details": {"title": "Parallel Booking Race"},
        }

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver") as client:
            tok_org = await login_renter(client, "renter.org@example.com")
            tok_person = await login_renter(client, "renter.person@example.com")

            async def _fire(idx: int) -> tuple[int, dict]:
                token = tok_org if idx % 2 == 0 else tok_person
                resp = await client.post(
                    "/api/v1/bookings",
                    json=payload,
                    headers={
                        "Authorization": f"Bearer {token}",
                        "Idempotency-Key": f"conc-{venue_id}-{idx}-{uuid.uuid4()}",
                    },
                )
                return resp.status_code, resp.json()

            results = await asyncio.gather(*[_fire(i) for i in range(50)])

        winners = [body for code, body in results if code == 201]
        losers = [body for code, body in results if code == 409]
        others = [(code, body) for code, body in results if code not in {201, 409}]

        assert others == [], f"Unexpected statuses: {others}"
        assert len(winners) == 1, f"Expected 1 winner, got {len(winners)}"
        assert len(losers) == 49, f"Expected 49 losers, got {len(losers)}"

        for loser in losers:
            assert loser["code"] == ErrorCode.SLOT_UNAVAILABLE
            assert "alternatives" in loser["details"]
            assert len(loser["details"]["alternatives"]) >= 1

        async with session_factory() as verify_db:
            db_bookings = (
                await verify_db.execute(select(Booking).where(Booking.venue_id == venue_id))
            ).scalars().all()
            assert len(db_bookings) == 1
            db_addon = await verify_db.get(Addon, addon_id)
            assert db_addon is not None
            assert db_addon.stock == 15
    finally:
        async with session_factory() as cleanup_db:
            if venue_id is not None:
                await cleanup_db.execute(delete(Booking).where(Booking.venue_id == venue_id))
                await cleanup_db.execute(delete(Venue).where(Venue.id == venue_id))
            if addon_id is not None:
                await cleanup_db.execute(delete(Addon).where(Addon.id == addon_id))
            await cleanup_db.commit()
        await engine.dispose()
