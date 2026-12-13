"""Tests for SSE stream tokens, permission/venue scoping, Last-Event-ID replay, heartbeat, and worker jobs."""

import io
import json
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from PIL import Image
from redis.asyncio import Redis
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.email import EmailAdapter, EmailResult
from app.adapters.registry import get_adapters
from app.core.config import Settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    BookingMode,
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
    StaffRoleName,
)
from app.core.models.auth import User
from app.core.models.content import CustomiserRequest, NotificationLog
from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment
from app.core.models.system import IdempotencyKey
from app.core.models.venues import Venue
from app.core.redis import get_redis
from app.core.security import create_access_token, hash_password
from app.main import create_app
from app.modules.realtime.router import router as realtime_router
from app.modules.realtime.service import (
    StreamIdentity,
    is_event_permitted,
    publish_staff_event,
)
from app.workers.jobs.images import _generate_variants_sync
from app.workers.jobs.notifications import compute_backoff_seconds, execute_notification_dispatch
from app.workers.jobs.retention import execute_retention_cleanup
from app.workers.jobs.webhooks_retry import enqueue_webhook_retry, execute_webhook_retry
from tests.conftest import FakeAdapterBundle, build_fake_adapters


async def _staff_token(client: AsyncClient, email: str, password: str) -> str:
    login = await client.post("/api/v1/staff/auth/login", json={"email": email, "password": password})
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return str(verify.json()["access_token"])


@pytest.fixture
async def realtime_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> AsyncIterator[tuple[AsyncClient, FakeAdapterBundle]]:
    adapters = build_fake_adapters(test_settings)
    app = create_app(test_settings)
    app.state.sse_heartbeat_interval = 0.08
    existing_paths = set(app.openapi().get("paths", {}).keys())
    if "/api/v1/staff/stream/token" not in existing_paths:
        app.include_router(realtime_router, prefix=test_settings.api_prefix)

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield seeded_db

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_adapters] = lambda: adapters.registry

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        yield client, adapters


def test_realtime_permission_and_venue_scope_filtering() -> None:
    v_allowed = new_uuid7()
    v_other = new_uuid7()

    coord_id = StreamIdentity(
        user_id=new_uuid7(),
        roles=frozenset({StaffRoleName.VENUE_COORDINATOR.value}),
        permissions=frozenset({"bookings.view", "venues.view"}),
        assigned_venue_ids=frozenset({v_allowed}),
    )
    assert is_event_permitted(
        coord_id,
        {"event": "request.created", "payload": {"venue_id": str(v_allowed)}},
    )
    assert not is_event_permitted(
        coord_id,
        {"event": "request.created", "payload": {"venue_id": str(v_other)}},
    )
    # Without payments.view or bookings.view, payment.captured is blocked
    venues_only = StreamIdentity(
        user_id=new_uuid7(),
        roles=frozenset({"custom"}),
        permissions=frozenset({"venues.view"}),
        assigned_venue_ids=None,
    )
    assert not is_event_permitted(venues_only, {"event": "payment.captured", "payload": {}})
    assert is_event_permitted(venues_only, {"event": "calendar.changed", "payload": {}})


async def test_sse_token_auth_replay_and_live_stream(
    realtime_client: tuple[AsyncClient, FakeAdapterBundle],
    redis_client: Redis,
) -> None:
    client, _adapters = realtime_client

    # Unauthenticated stream -> 401
    unauth = await client.get("/api/v1/staff/stream")
    assert unauth.status_code == 401
    assert unauth.json()["code"] == ErrorCode.UNAUTHENTICATED

    # Renter cannot mint stream token -> 403
    renter_login = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    renter_tok = renter_login.json()["access_token"]
    renter_stream = await client.post(
        "/api/v1/staff/stream/token",
        headers={"Authorization": f"Bearer {renter_tok}"},
    )
    assert renter_stream.status_code == 403

    # Staff mints short-lived token
    admin_tok = await _staff_token(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    tok_resp = await client.post(
        "/api/v1/staff/stream/token",
        headers={"Authorization": f"Bearer {admin_tok}"},
    )
    assert tok_resp.status_code == 200
    stream_token = tok_resp.json()["token"]
    assert tok_resp.json()["expires_in"] == 120

    # Publish two events before connecting -> test Last-Event-ID replay
    ev1_id = await publish_staff_event(
        redis_client,
        event_type="request.created",
        payload={"booking_ref": "VH-2026-0001"},
    )
    ev2_id = await publish_staff_event(
        redis_client,
        event_type="payment.captured",
        payload={"booking_ref": "VH-2026-0001", "amount_paise": 500000},
    )
    assert ev2_id > ev1_id

    async with client.stream(
        "GET",
        "/api/v1/staff/stream",
        params={"token": stream_token, "last_event_id": ev1_id, "max_events": 1},
    ) as stream_resp:
        assert stream_resp.status_code == 200
        body = (await stream_resp.aread()).decode("utf-8")
        assert f"id: {ev2_id}" in body
        assert "event: payment.captured" in body
        assert "VH-2026-0001" in body

    # Verify heartbeat arrives quickly with configured test interval
    async with client.stream(
        "GET",
        "/api/v1/staff/stream",
        params={"token": stream_token, "max_heartbeats": 1},
    ) as hb_resp:
        assert hb_resp.status_code == 200
        hb_body = (await hb_resp.aread()).decode("utf-8")
    assert ": heartbeat" in hb_body

    # Also test Bearer header authentication on /staff/stream
    async with client.stream(
        "GET",
        "/api/v1/staff/stream",
        params={"max_heartbeats": 1},
        headers={"Authorization": f"Bearer {admin_tok}"},
    ) as bearer_resp:
        assert bearer_resp.status_code == 200

    # Invalid stream token -> 401
    bad_tok = await client.get("/api/v1/staff/stream", params={"token": "nonexistent"})
    assert bad_tok.status_code == 401

    # Renter Bearer on /staff/stream -> 403
    renter_stream_err = await client.get(
        "/api/v1/staff/stream",
        headers={"Authorization": f"Bearer {renter_tok}"},
    )
    assert renter_stream_err.status_code == 403


async def test_retention_cleanup_job(
    seeded_db: AsyncSession,
    redis_client: Redis,
) -> None:
    now = datetime.now(UTC)
    old_req = CustomiserRequest(
        raw_text="Old query",
        parsed={},
        results=[],
        created_at=now - timedelta(days=45),
    )
    recent_req = CustomiserRequest(
        raw_text="Recent query",
        parsed={},
        results=[],
        created_at=now - timedelta(days=5),
    )
    expired_idem = IdempotencyKey(
        key="old-key",
        method="POST",
        path="/api/v1/bookings",
        request_hash="abc",
        status_code=201,
        expires_at=now - timedelta(hours=1),
    )
    seeded_db.add_all([old_req, recent_req, expired_idem])
    await seeded_db.commit()

    await redis_client.set("realtime:stream_token:stale", "{}")
    await redis_client.zadd(
        "realtime:stream_tokens:index",
        {"realtime:stream_token:stale": (now - timedelta(minutes=5)).timestamp()},
    )
    await redis_client.set("otp:stale_no_ttl", "123456")

    counts = await execute_retention_cleanup(seeded_db, redis_client, now_utc=now)
    assert counts["customiser_deleted"] == 1
    assert counts["idempotency_deleted"] == 1
    assert counts["stream_tokens_cleaned"] == 1
    assert counts["otp_cleaned"] == 1

    remaining = (await seeded_db.execute(select(func.count()).select_from(CustomiserRequest))).scalar_one()
    assert remaining == 1


class FailingEmailAdapter(EmailAdapter):
    async def send_email(self, **_kwargs: object) -> EmailResult:
        raise RuntimeError("SMTP server unavailable")


async def test_notification_dispatch_retry_dlq_and_webhook_retry(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> None:
    adapters = build_fake_adapters(test_settings)
    assert compute_backoff_seconds(1) == 20
    assert compute_backoff_seconds(2) == 40

    # Successful SMS dispatch
    sms_log = NotificationLog(
        id=new_uuid7(),
        event=NotificationEvent.PAYMENT_RECEIVED.value,
        channel=NotificationChannel.SMS.value,
        recipient="+919900000001",
        body="Payment confirmed for VH-2026-0001.",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add(sms_log)
    await seeded_db.commit()

    res_status = await execute_notification_dispatch(
        seeded_db, redis_client, adapters.registry, notification_log_id=str(sms_log.id)
    )
    assert res_status == NotificationDeliveryStatus.SENT.value
    assert len(adapters.sms.sent_messages) == 1

    # Failed Email at max_attempts -> FAILED + DLQ
    fail_adapters = build_fake_adapters(test_settings)
    fail_adapters.registry.email = FailingEmailAdapter()
    email_log = NotificationLog(
        id=new_uuid7(),
        event=NotificationEvent.BOOKING_REQUESTED.value,
        channel=NotificationChannel.EMAIL.value,
        recipient="renter@example.com",
        subject="Booking update",
        body="Body",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add(email_log)
    await seeded_db.commit()

    fail_status = await execute_notification_dispatch(
        seeded_db,
        redis_client,
        fail_adapters.registry,
        notification_log_id=str(email_log.id),
        attempt=4,
        max_attempts=4,
    )
    assert fail_status == NotificationDeliveryStatus.FAILED.value
    dlq_entries = await redis_client.lrange("jobs:dlq", 0, -1)
    assert any(str(email_log.id) in item for item in dlq_entries)

    # Webhook retry -> dead-lettered after max attempts
    def _handler(_request: httpx.Request) -> httpx.Response:
        return httpx.Response(502, json={"error": "bad gateway"})

    async with httpx.AsyncClient(transport=httpx.MockTransport(_handler)) as mock_http:
        await enqueue_webhook_retry(
            redis_client,
            webhook_id="wh_test_1",
            target_url="https://hooks.example.test/cb",
            payload={"event": "payment.captured"},
            attempt=5,
        )
        raw_rec = await redis_client.lpop("webhooks:retry_queue")
        assert raw_rec is not None
        wh_status = await execute_webhook_retry(
            redis_client,
            record=json.loads(raw_rec),
            max_attempts=5,
            client=mock_http,
        )
        assert wh_status == "dead_lettered"


def test_image_variants_sync_produces_webp_and_blurhash() -> None:
    img = Image.new("RGB", (800, 600), color=(20, 35, 60))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    variants, bh_hash, w, h = _generate_variants_sync(buf.getvalue())
    assert set(variants.keys()) == {"thumb", "card", "hero", "full"}
    assert len(bh_hash) >= 6
    assert (w, h) == (800, 600)


_ = (BookingMode, User, StaffRole, UserRole, UserVenueAssignment, Venue, create_access_token, hash_password)
