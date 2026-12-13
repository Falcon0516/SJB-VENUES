"""Tests for settings registry, audit filtering, idempotency, rate limit, and canonical error shape."""

import pytest
from httpx import AsyncClient
from redis.asyncio import Redis

from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.core.idempotency import IdempotencyStore, compute_request_hash
from app.core.rate_limit import consume_rate_limit


async def _super_token(client: AsyncClient) -> str:
    login = await client.post(
        "/api/v1/staff/auth/login",
        json={"email": "super@sjbit.edu.in", "password": "SjbSuper@2026!"},
    )
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    return str(verify.json()["access_token"])


async def test_settings_public_validation_versioning_and_restore(api_client: AsyncClient) -> None:
    pub = await api_client.get("/api/v1/settings/public")
    assert pub.status_code == 200
    pub_json = pub.json()
    assert pub_json["booking.advance_window_days"] == 30
    assert pub_json["booking.hold_minutes"] == 15
    assert "ai.monthly_budget_paise" not in pub_json

    token = await _super_token(api_client)

    # Invalid value -> CONFIG_INVALID
    bad_weights = await api_client.put(
        "/api/v1/admin/settings/ai.weights",
        json={
            "value": {
                "capacity": 0.9,
                "facilities": 0.9,
                "budget": 0.0,
                "availability": 0.0,
                "extras": 0.0,
            }
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert bad_weights.status_code == 422
    assert bad_weights.json()["code"] == ErrorCode.CONFIG_INVALID

    # Unknown setting key -> CONFIG_INVALID
    unknown = await api_client.put(
        "/api/v1/admin/settings/nonexistent.key",
        json={"value": 123},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert unknown.status_code == 422
    assert unknown.json()["code"] == ErrorCode.CONFIG_INVALID

    # Valid update creates version 2 and invalidates /settings/public cache
    upd = await api_client.put(
        "/api/v1/admin/settings/booking.hold_minutes",
        json={"value": 25, "change_note": "Extend hold for demo"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert upd.status_code == 200
    assert upd.json()["version"] == 2
    assert upd.json()["value"] == 25

    pub_after = (await api_client.get("/api/v1/settings/public")).json()
    assert pub_after["booking.hold_minutes"] == 25

    # Restore version 1
    restore = await api_client.post(
        "/api/v1/admin/settings/booking.hold_minutes/restore/1",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert restore.status_code == 200
    assert restore.json()["version"] == 3
    assert restore.json()["value"] == 15

    # Audit log recorded the settings updates with human-readable summary & diff
    audit_resp = await api_client.get(
        "/api/v1/admin/audit?entity=setting&entity_id=booking.hold_minutes",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert audit_resp.status_code == 200
    items = audit_resp.json()["items"]
    assert len(items) >= 2
    first_item = items[0]
    assert first_item["summary"]
    assert "booking.hold_minutes" in first_item["summary"]
    assert any(d["field"] == "value" for d in first_item["diff"])

    # Alias query parameters (actor, from, to) & CSV export (audit.view gated)
    actor_id = first_item["actor_id"]
    alias_resp = await api_client.get(
        "/api/v1/admin/audit",
        params={
            "actor": actor_id,
            "from": "2020-01-01T00:00:00Z",
            "to": "2035-01-01T00:00:00Z",
            "entity": "setting",
            "entity_id": "booking.hold_minutes",
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert alias_resp.status_code == 200
    assert len(alias_resp.json()["items"]) >= 2

    export_resp = await api_client.get(
        "/api/v1/admin/audit/export",
        params={
            "actor": actor_id,
            "entity": "setting",
            "entity_id": "booking.hold_minutes",
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert export_resp.status_code == 200
    assert export_resp.headers["content-type"].startswith("text/csv")
    assert "audit-logs.csv" in export_resp.headers["content-disposition"]
    assert "id,created_at,actor_id,actor_role,action,entity,entity_id,summary,diff,before,after,ip,request_id" in export_resp.text
    assert "booking.hold_minutes" in export_resp.text

    # Future 'from' timestamp filters out earlier records cleanly
    empty_export = await api_client.get(
        "/api/v1/admin/audit/export",
        params={"from": "2099-01-01T00:00:00Z", "entity": "setting"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert empty_export.status_code == 200
    assert len(empty_export.text.strip().splitlines()) == 1


async def test_idempotency_store_and_conflict(redis_client: Redis) -> None:
    store = IdempotencyStore(redis_client)
    h1 = compute_request_hash("POST", "/api/v1/bookings", "user-1", {"venue": "a"})
    h2 = compute_request_hash("POST", "/api/v1/bookings", "user-1", {"venue": "b"})

    assert await store.lookup(actor_scope="user-1", path="/api/v1/bookings", key="k1", request_hash=h1) is None
    assert await store.acquire_lock(actor_scope="user-1", path="/api/v1/bookings", key="k1") is True
    assert await store.acquire_lock(actor_scope="user-1", path="/api/v1/bookings", key="k1") is False

    await store.store(
        actor_scope="user-1",
        path="/api/v1/bookings",
        key="k1",
        request_hash=h1,
        status_code=201,
        response_body={"id": "bk_123"},
    )
    await store.release_lock(actor_scope="user-1", path="/api/v1/bookings", key="k1")

    hit = await store.lookup(actor_scope="user-1", path="/api/v1/bookings", key="k1", request_hash=h1)
    assert hit is not None
    assert hit.status_code == 201
    assert hit.response_body == {"id": "bk_123"}

    with pytest.raises(AppError) as exc:
        await store.lookup(actor_scope="user-1", path="/api/v1/bookings", key="k1", request_hash=h2)
    assert exc.value.code == ErrorCode.IDEMPOTENCY_CONFLICT


async def test_redis_token_bucket_rate_limiter(redis_client: Redis) -> None:
    await consume_rate_limit(redis_client, bucket_key="test:bucket", capacity=2, refill_per_second=0.01)
    await consume_rate_limit(redis_client, bucket_key="test:bucket", capacity=2, refill_per_second=0.01)
    with pytest.raises(AppError) as exc:
        await consume_rate_limit(redis_client, bucket_key="test:bucket", capacity=2, refill_per_second=0.01)
    assert exc.value.code == ErrorCode.RATE_LIMITED
    assert exc.value.status_code == 429
    assert "Retry-After" in exc.value.headers


async def test_canonical_error_shape_and_health_probes(
    api_client: AsyncClient,
    fake_adapters,
) -> None:
    # Health probes
    hz = await api_client.get("/healthz")
    assert hz.status_code == 200
    assert hz.json()["status"] == "ok"

    rz_ok = await api_client.get("/readyz")
    assert rz_ok.status_code == 200
    assert rz_ok.json()["status"] == "ready"

    fake_adapters.storage.healthy = False
    rz_fail = await api_client.get("/readyz")
    assert rz_fail.status_code == 503
    assert set(rz_fail.json().keys()) == {"code", "message", "details"}
    assert rz_fail.json()["code"] == ErrorCode.SERVICE_UNAVAILABLE
    fake_adapters.storage.healthy = True

    # Validation error shape
    val_err = await api_client.post("/api/v1/auth/email/request-otp", json={"email": "not-an-email"})
    assert val_err.status_code == 422
    assert set(val_err.json().keys()) == {"code", "message", "details"}
    assert val_err.json()["code"] == ErrorCode.VALIDATION_ERROR
    assert "errors" in val_err.json()["details"]

    # 404 error shape
    not_found = await api_client.get("/api/v1/does-not-exist")
    assert not_found.status_code == 404
    assert set(not_found.json().keys()) == {"code", "message", "details"}
    assert not_found.json()["code"] == ErrorCode.NOT_FOUND

    # Dynamic feature flag setting & /metrics endpoint
    token = await _super_token(api_client)
    flag_resp = await api_client.put(
        "/api/v1/admin/settings/flags.demo_banner",
        json={"value": True},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert flag_resp.status_code == 200
    assert flag_resp.json()["value"] is True
    assert (await api_client.get("/api/v1/settings/public")).json()["flags.demo_banner"] is True

    all_settings = await api_client.get(
        "/api/v1/admin/settings",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert all_settings.status_code == 200
    assert any(item["key"] == "flags.demo_banner" for item in all_settings.json())

    # Oversized Content-Length rejected cleanly
    too_big = await api_client.post(
        "/api/v1/auth/email/request-otp",
        content=b"{}",
        headers={"Content-Length": str(50 * 1024 * 1024), "Content-Type": "application/json"},
    )
    assert too_big.status_code == 413
    assert too_big.json()["code"] == ErrorCode.UPLOAD_INVALID

    metrics = await api_client.get("/metrics")
    assert metrics.status_code == 200
    assert "sjb_api_up 1" in metrics.text
