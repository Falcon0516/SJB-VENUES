"""Shared pytest fixtures: isolated Postgres test DB, Redis, fake adapters, factories, and freezegun."""

import asyncio
import os
import subprocess
import sys
import uuid
from collections.abc import AsyncIterator, Iterator
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

import factory
import pytest
from freezegun import freeze_time as _freeze_time
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncEngine, AsyncSession, create_async_engine

from app.adapters.auth_provider import DevAuthProvider
from app.adapters.email import EmailAdapter, EmailResult
from app.adapters.llm import NoneLLMAdapter
from app.adapters.payment_provider import MockPaymentProvider
from app.adapters.push import LogPushAdapter
from app.adapters.registry import AdapterRegistry, get_adapters
from app.adapters.sms import ConsoleSMSAdapter
from app.adapters.storage import PresignedUpload, StorageAdapter
from app.core.config import Settings, get_settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    AppEnv,
    BookingMode,
    BookingStatus,
    RenterType,
    StaffRoleName,
    UserRoleType,
    VenueStatus,
)
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking
from app.core.models.venues import ApprovalPolicy, Venue
from app.core.redis import get_redis
from app.core.security import hash_password
from app.core.seed import run_seed_min
from app.main import create_app

BACKEND_DIR = Path(__file__).resolve().parents[1]


class RecordingEmailAdapter(EmailAdapter):
    """In-memory email adapter capturing outbound messages for test assertions."""

    def __init__(self) -> None:
        self.sent: list[dict[str, Any]] = []

    async def send_email(
        self,
        *,
        to: str,
        subject: str,
        body_text: str,
        body_html: str | None = None,
        attachments: list[tuple[str, bytes, str]] | None = None,
    ) -> EmailResult:
        msg_id = f"<test-{len(self.sent) + 1}@sjbit.local>"
        self.sent.append(
            {
                "to": to,
                "subject": subject,
                "body_text": body_text,
                "body_html": body_html,
                "attachments": attachments or [],
                "message_id": msg_id,
            }
        )
        return EmailResult(message_id=msg_id, provider="recording", status="sent")


class InMemoryStorageAdapter(StorageAdapter):
    """Fake object storage adapter for fast offline unit & API tests."""

    def __init__(self) -> None:
        self.objects: dict[tuple[str, str], tuple[bytes, str]] = {}
        self.healthy = True

    async def presign_put(
        self, *, bucket: str, key: str, content_type: str, expires_in: int = 900
    ) -> PresignedUpload:
        return PresignedUpload(
            upload_url=f"http://storage.test/{bucket}/{key}?sig=put",
            storage_key=key,
            bucket=bucket,
            public_url=self.build_public_url(key) if bucket == "public-media" else None,
            headers={"Content-Type": content_type},
            expires_in=expires_in,
        )

    async def presign_get(self, *, bucket: str, key: str, expires_in: int = 300) -> str:
        return f"http://storage.test/{bucket}/{key}?sig=get&exp={expires_in}"

    async def put_bytes(self, *, bucket: str, key: str, data: bytes, content_type: str) -> str:
        self.objects[(bucket, key)] = (data, content_type)
        return self.build_public_url(key)

    async def get_bytes(self, *, bucket: str, key: str) -> bytes:
        return self.objects[(bucket, key)][0]

    async def head_object(self, *, bucket: str, key: str) -> dict[str, Any]:
        data, content_type = self.objects[(bucket, key)]
        return {"ContentLength": len(data), "ContentType": content_type}

    async def delete_object(self, *, bucket: str, key: str) -> None:
        self.objects.pop((bucket, key), None)

    def build_public_url(self, key: str) -> str:
        return f"http://localhost:9000/public-media/{key.lstrip('/')}"

    async def ping(self) -> bool:
        return self.healthy


@dataclass
class FakeAdapterBundle:
    auth: DevAuthProvider
    payment: MockPaymentProvider
    sms: ConsoleSMSAdapter
    email: RecordingEmailAdapter
    storage: InMemoryStorageAdapter
    push: LogPushAdapter
    llm: NoneLLMAdapter
    registry: AdapterRegistry = field(init=False)

    def __post_init__(self) -> None:
        self.registry = AdapterRegistry(
            auth=self.auth,
            payment=self.payment,
            sms=self.sms,
            email=self.email,
            storage=self.storage,
            push=self.push,
            llm=self.llm,
        )


def build_fake_adapters(settings: Settings) -> FakeAdapterBundle:
    return FakeAdapterBundle(
        auth=DevAuthProvider(settings.secret_key),
        payment=MockPaymentProvider(settings.razorpay_key_secret, settings.razorpay_webhook_secret),
        sms=ConsoleSMSAdapter(),
        email=RecordingEmailAdapter(),
        storage=InMemoryStorageAdapter(),
        push=LogPushAdapter(),
        llm=NoneLLMAdapter(),
    )


class UserFactory(factory.Factory):
    class Meta:
        model = User

    id = factory.LazyFunction(new_uuid7)
    name = factory.Sequence(lambda n: f"Test User {n}")
    email = factory.Sequence(lambda n: f"user{n}@example.com")
    phone = factory.Sequence(lambda n: f"+9198000{n:05d}")
    auth_providers = factory.LazyFunction(lambda: ["password"])
    password_hash = factory.LazyFunction(lambda: hash_password("TestPass@123"))
    role_type = UserRoleType.RENTER.value
    renter_type = RenterType.EXTERNAL_INDIVIDUAL.value
    is_verified = True
    is_blocked = False
    locale = "en"


class VenueFactory(factory.Factory):
    class Meta:
        model = Venue

    id = factory.LazyFunction(new_uuid7)
    slug = factory.Sequence(lambda n: f"venue-{n}")
    name = factory.Sequence(lambda n: f"Seminar Hall {n}")
    category = "seminar_hall"
    description = "Air-conditioned academic seminar venue at SJB Institute of Technology."
    capacity = 120
    location_text = "Academic Block A, SJBIT Campus"
    booking_mode = BookingMode.REQUEST.value
    status = VenueStatus.ACTIVE.value
    buffer_minutes = 30
    min_lead_hours = 24
    max_advance_days = 30
    hours = factory.LazyFunction(
        lambda: {"mon": {"open": "08:00", "close": "20:00", "closed": False}}
    )
    tags = factory.LazyFunction(lambda: ["seminar"])


class BookingFactory(factory.Factory):
    class Meta:
        model = Booking

    id = factory.LazyFunction(new_uuid7)
    user_id = factory.LazyFunction(new_uuid7)
    venue_id = factory.LazyFunction(new_uuid7)
    renter_type = RenterType.EXTERNAL_INDIVIDUAL.value
    starts_at = factory.LazyFunction(
        lambda: datetime.now(UTC).replace(minute=0, second=0, microsecond=0) + timedelta(days=5)
    )
    ends_at = factory.LazyAttribute(lambda obj: obj.starts_at + timedelta(hours=3))
    buffer_minutes = 30
    status = BookingStatus.DRAFT.value
    version = 1
    price_snapshot = factory.LazyFunction(lambda: {"total_paise": 500_000})
    total_paise = 500_000
    event_details = factory.LazyFunction(lambda: {"title": "Technical Workshop"})
    attendees = 50


class ApprovalPolicyFactory(factory.Factory):
    class Meta:
        model = ApprovalPolicy

    id = factory.LazyFunction(new_uuid7)
    name = factory.Sequence(lambda n: f"Policy {n}")
    mode = "any_one"
    steps = factory.LazyFunction(
        lambda: [
            {"order": 1, "role": StaffRoleName.ADMINISTRATION.value},
            {"order": 1, "role": StaffRoleName.PRINCIPAL.value},
        ]
    )


def _get_test_db_url() -> str:
    return os.environ.get("TEST_DATABASE_URL") or get_settings().test_database_url


def _get_test_redis_url() -> str:
    base = os.environ.get("REDIS_URL") or get_settings().redis_url
    if base.endswith("/0"):
        return base[:-2] + "/1"
    return base


def run_alembic_cmd(*args: str, db_url: str) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env["DATABASE_URL"] = db_url
    return subprocess.run(
        [sys.executable, "-m", "alembic", *args],
        cwd=str(BACKEND_DIR),
        env=env,
        capture_output=True,
        text=True,
        check=True,
    )


@pytest.fixture(scope="session")
def test_db_url() -> str:
    return _get_test_db_url()


@pytest.fixture(scope="session")
def migrated_db(test_db_url: str) -> str:
    """Ensure the isolated test database is migrated to head."""
    run_alembic_cmd("upgrade", "head", db_url=test_db_url)
    return test_db_url


@pytest.fixture
async def db_engine(migrated_db: str) -> AsyncIterator[AsyncEngine]:
    engine = create_async_engine(migrated_db, pool_pre_ping=True)
    try:
        yield engine
    finally:
        await engine.dispose()


@pytest.fixture
async def db_session(db_engine: AsyncEngine) -> AsyncIterator[AsyncSession]:
    """Transaction-per-test session using SAVEPOINT so service commits roll back cleanly."""
    async with db_engine.connect() as conn:
        trans = await conn.begin()
        session = AsyncSession(
            bind=conn,
            expire_on_commit=False,
            autoflush=False,
            join_transaction_mode="create_savepoint",
        )
        try:
            yield session
        finally:
            await session.close()
            await trans.rollback()


@pytest.fixture
async def seeded_db(db_session: AsyncSession) -> AsyncSession:
    """Test DB session populated with minimal foundation seed (roles, settings, users)."""
    await run_seed_min(db_session)
    return db_session


@pytest.fixture
async def redis_client() -> AsyncIterator[Redis]:
    client = Redis.from_url(_get_test_redis_url(), decode_responses=True)
    await client.flushdb()
    try:
        yield client
    finally:
        await client.flushdb()
        await client.aclose()


@pytest.fixture
def test_settings(test_db_url: str) -> Settings:
    return Settings(
        app_env=AppEnv.LOCAL,
        database_url=test_db_url,
        test_database_url=test_db_url,
        redis_url=_get_test_redis_url(),
        secret_key="test-secret-key-for-automated-pytest-suite-minimum-32-bytes",
        public_base_url="http://localhost:8000",
        s3_public_endpoint="http://localhost:9000",
        cdn_base_url="http://localhost:9000/public-media",
    )


@pytest.fixture
def fake_adapters(test_settings: Settings) -> FakeAdapterBundle:
    return build_fake_adapters(test_settings)


@pytest.fixture
async def api_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> AsyncIterator[AsyncClient]:
    """AsyncClient wired to isolated DB transaction, test Redis DB, and fake adapters."""
    app = create_app(test_settings)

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


@pytest.fixture
def freeze_time() -> Iterator[Any]:
    with _freeze_time("2026-12-10T06:00:00Z") as frozen:
        yield frozen


@pytest.fixture
def create_user_in_db(db_session: AsyncSession):
    async def _create(**kwargs: Any) -> User:
        user: User = UserFactory.build(**kwargs)
        db_session.add(user)
        await db_session.flush()
        db_session.add(Profile(user_id=user.id))
        await db_session.flush()
        return user

    return _create


@pytest.fixture
def create_venue_in_db(db_session: AsyncSession):
    async def _create(**kwargs: Any) -> Venue:
        venue: Venue = VenueFactory.build(**kwargs)
        db_session.add(venue)
        await db_session.flush()
        return venue

    return _create


# Re-export uuid helper to satisfy linters
_ = (asyncio, uuid)
