"""Fixtures for invoice unit and API tests."""

from collections.abc import AsyncIterator
from typing import Any

import pytest
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.models.auth import User
from app.core.redis import get_redis
from app.core.security import create_access_token
from app.main import create_app
from app.modules.invoices.router import (
    admin_router as invoice_admin_router,
)
from app.modules.invoices.router import (
    booking_router as invoice_booking_router,
)
from app.modules.invoices.router import (
    public_router as invoice_public_router,
)
from app.modules.invoices.router import (
    staff_router as invoice_staff_router,
)
from app.modules.notifications.router import (
    admin_router as notif_admin_router,
)
from app.modules.notifications.router import (
    me_router as notif_me_router,
)
from app.modules.notifications.router import (
    public_assets_router as notif_assets_router,
)
from app.modules.notifications.router import (
    staff_router as notif_staff_router,
)
from app.modules.payments.router import (
    dev_router as pay_dev_router,
)
from app.modules.payments.router import (
    me_router as pay_me_router,
)
from app.modules.payments.router import (
    router as pay_router,
)
from app.modules.payments.router import (
    staff_deposits_router as pay_staff_deposits_router,
)
from app.modules.payments.router import (
    staff_payments_router as pay_staff_router,
)
from app.modules.payments.router import (
    webhooks_router as pay_webhooks_router,
)
from tests.conftest import FakeAdapterBundle


def mount_a04_routers(app: FastAPI, prefix: str = "/api/v1") -> None:
    app.include_router(pay_router, prefix=prefix)
    app.include_router(pay_me_router, prefix=prefix)
    app.include_router(pay_staff_router, prefix=prefix)
    app.include_router(pay_staff_deposits_router, prefix=prefix)
    app.include_router(pay_webhooks_router, prefix=prefix)
    app.include_router(pay_dev_router, prefix=prefix)
    app.include_router(invoice_booking_router, prefix=prefix)
    app.include_router(invoice_staff_router, prefix=prefix)
    app.include_router(invoice_public_router, prefix=prefix)
    app.include_router(invoice_admin_router, prefix=prefix)
    app.include_router(notif_me_router, prefix=prefix)
    app.include_router(notif_staff_router, prefix=prefix)
    app.include_router(notif_admin_router, prefix=prefix)
    app.include_router(notif_assets_router, prefix=prefix)


def auth_headers_for_user(user: User) -> dict[str, str]:
    token, _exp = create_access_token(user.id, user.role_type)
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture
async def a04_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncIterator[AsyncClient]:
    app = create_app(test_settings)
    mount_a04_routers(app, prefix=test_settings.api_prefix)

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield seeded_db

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_settings] = lambda: test_settings
    app.dependency_overrides[get_adapters] = lambda: fake_adapters.registry

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        yield client


_ = Any
