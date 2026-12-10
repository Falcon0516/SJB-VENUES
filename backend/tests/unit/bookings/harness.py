"""Shared A03 test harness: mounts A03 routers on FastAPI and provides venue/rate/user seeders."""

import contextlib
import uuid
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from typing import Any

from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    AddonUnit,
    BookingMode,
    RenterCategory,
    StaffRoleName,
    UserRoleType,
    VenueStatus,
)
from app.core.models.auth import Profile, User
from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment
from app.core.models.venues import Addon, RateCard, Venue, VenueAddon
from app.core.redis import get_redis
from app.core.security import create_access_token, hash_password
from app.main import create_app
from app.modules.approvals.router import (
    admin_escalation_router,
    admin_policies_router,
)
from app.modules.approvals.router import (
    staff_router as approvals_staff_router,
)
from app.modules.availability.router import (
    admin_router as avail_admin_router,
)
from app.modules.availability.router import (
    holds_router as avail_holds_router,
)
from app.modules.availability.router import (
    public_router as avail_public_router,
)
from app.modules.availability.router import (
    staff_router as avail_staff_router,
)
from app.modules.bookings.router import pass_router as bookings_pass_router
from app.modules.bookings.router import router as bookings_router
from app.modules.bookings.router import staff_router as bookings_staff_router
from tests.conftest import FakeAdapterBundle

# Pre-import optional sibling pricing module before any freezegun test block runs
with contextlib.suppress(Exception):
    import app.modules.pricing.service  # noqa: F401


def mount_a03_routers(app: FastAPI, prefix: str = "/api/v1") -> None:
    """Attach A03 routers if not already mounted by app.main."""
    existing_paths = {getattr(r, "path", "") for r in app.routes}
    if f"{prefix}/bookings" not in existing_paths:
        app.include_router(avail_public_router, prefix=prefix)
        app.include_router(avail_holds_router, prefix=prefix)
        app.include_router(avail_staff_router, prefix=prefix)
        app.include_router(avail_admin_router, prefix=prefix)
        app.include_router(admin_escalation_router, prefix=prefix)
        app.include_router(admin_policies_router, prefix=prefix)
        app.include_router(bookings_staff_router, prefix=prefix)
        app.include_router(approvals_staff_router, prefix=prefix)
        app.include_router(bookings_router, prefix=prefix)
        app.include_router(bookings_pass_router, prefix=prefix)


def build_a03_test_app(
    *,
    test_settings: Settings,
    db_session: AsyncSession,
    redis_client: Redis,
    fake_adapters: FakeAdapterBundle,
) -> FastAPI:
    app = create_app(test_settings)
    mount_a03_routers(app, prefix=test_settings.api_prefix)

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield db_session

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry
    return app


async def open_a03_client(app: FastAPI) -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://testserver")


async def login_renter(client: AsyncClient, email: str = "renter.org@example.com") -> str:
    resp = await client.post(
        "/api/v1/auth/login",
        json={"identifier": email, "password": "SjbRenter@2026!"},
    )
    assert resp.status_code == 200, resp.text
    return str(resp.json()["access_token"])


async def login_staff(client: AsyncClient, email: str, password: str) -> str:
    login = await client.post(
        "/api/v1/staff/auth/login",
        json={"email": email, "password": password},
    )
    assert login.status_code == 200, login.text
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200, verify.text
    return str(verify.json()["access_token"])


async def seed_venue_with_rates(
    db: AsyncSession,
    *,
    slug: str,
    name: str,
    capacity: int = 200,
    booking_mode: BookingMode = BookingMode.REQUEST,
    approval_policy_id: uuid.UUID | None = None,
    tags: list[str] | None = None,
    hourly_paise: int | None = 500_000,
    half_day_paise: int | None = 1_500_000,
    full_day_paise: int | None = 2_800_000,
    half_day_hours: int = 4,
    full_day_hours: int = 8,
    cleaning_fee_paise: int = 200_000,
    weekend_surcharge_pct: int = 15,
    buffer_minutes: int = 30,
    min_lead_hours: int = 24,
    max_advance_days: int = 30,
    hours: dict[str, Any] | None = None,
    status_val: VenueStatus = VenueStatus.ACTIVE,
) -> Venue:
    default_hours = hours or {
        "mon": {"open": "08:00", "close": "20:00", "closed": False},
        "tue": {"open": "08:00", "close": "20:00", "closed": False},
        "wed": {"open": "08:00", "close": "20:00", "closed": False},
        "thu": {"open": "08:00", "close": "20:00", "closed": False},
        "fri": {"open": "08:00", "close": "20:00", "closed": False},
        "sat": {"open": "08:00", "close": "20:00", "closed": False},
        "sun": {"open": "08:00", "close": "20:00", "closed": True},
    }
    venue = Venue(
        id=new_uuid7(),
        slug=slug,
        name=name,
        category="auditorium" if capacity >= 500 else "seminar_hall",
        description=f"{name} at SJB Institute of Technology campus.",
        capacity=capacity,
        location_text="SJBIT Campus, Kengeri, Bengaluru",
        booking_mode=booking_mode.value,
        approval_policy_id=approval_policy_id,
        status=status_val.value,
        buffer_minutes=buffer_minutes,
        min_lead_hours=min_lead_hours,
        max_advance_days=max_advance_days,
        hours=default_hours,
        tags=tags or [],
        cleaning_fee_paise=cleaning_fee_paise,
    )
    db.add(venue)
    await db.flush()

    for cat in (RenterCategory.EXTERNAL_ORGANISATION.value, RenterCategory.EXTERNAL_INDIVIDUAL.value):
        db.add(
            RateCard(
                venue_id=venue.id,
                renter_category=cat,
                hourly_paise=hourly_paise,
                half_day_paise=half_day_paise,
                full_day_paise=full_day_paise,
                half_day_hours=half_day_hours,
                full_day_hours=full_day_hours,
                weekend_rule={"surcharge_percent": weekend_surcharge_pct}
                if weekend_surcharge_pct
                else None,
                is_active=True,
            )
        )
    await db.flush()
    return venue


async def seed_addon_for_venue(
    db: AsyncSession,
    *,
    venue: Venue,
    slug: str,
    name: str,
    price_paise: int = 2_500,
    unit: AddonUnit = AddonUnit.PIECE,
    stock: int | None = 100,
    min_qty: int = 1,
    max_qty: int = 100,
) -> Addon:
    addon = Addon(
        id=new_uuid7(),
        slug=slug,
        name=name,
        unit=unit.value,
        price_paise=price_paise,
        min_qty=min_qty,
        max_qty=max_qty,
        stock=stock,
        is_active=True,
    )
    db.add(addon)
    await db.flush()
    db.add(VenueAddon(venue_id=venue.id, addon_id=addon.id))
    await db.flush()
    return addon


async def create_coordinator_with_token(
    db: AsyncSession,
    *,
    allowed_venue: Venue,
    email: str = "coord.a03@sjbit.local",
) -> tuple[User, str]:
    user = User(
        id=new_uuid7(),
        name="Venue Coordinator A03",
        email=email,
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("CoordPass@2026!"),
        is_verified=True,
    )
    db.add(user)
    await db.flush()
    db.add(Profile(user_id=user.id, organisation="SJBIT"))
    role = (
        await db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    db.add(UserRole(user_id=user.id, role_id=role.id))
    db.add(UserVenueAssignment(user_id=user.id, venue_id=allowed_venue.id))
    await db.flush()
    token, _ = create_access_token(user.id, UserRoleType.STAFF.value)
    return user, token


def future_ist_slot(
    days_ahead: int = 5,
    start_hour_ist: int = 10,
    duration_hours: int = 3,
) -> tuple[datetime, datetime]:
    """Return UTC (starts_at, ends_at) landing on a non-Sunday IST day at the requested IST hour."""
    now_utc = datetime.now(UTC).replace(minute=0, second=0, microsecond=0)
    target_date = (now_utc + timedelta(days=days_ahead)).date()
    while target_date.weekday() == 6:  # avoid Sunday (closed by default)
        target_date += timedelta(days=1)
    # IST is UTC+5:30 -> UTC = IST - 5h30m
    start_utc = datetime(
        target_date.year, target_date.month, target_date.day, start_hour_ist, 0, tzinfo=UTC
    ) - timedelta(hours=5, minutes=30)
    return start_utc, start_utc + timedelta(hours=duration_hours)
