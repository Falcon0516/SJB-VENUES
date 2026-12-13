"""Unit tests for Grok/Python <=160-char SMS formatter, HOD resolver, and FIFO SMS queue worker."""

import asyncio
import json
import time
from datetime import timedelta
from typing import Any

import httpx
import pytest
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse, NoneLLMAdapter
from app.adapters.sms import ConsoleSMSAdapter, SMSAdapter, SMSResult
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import (
    AppEnv,
    NotificationChannel,
    NotificationDeliveryStatus,
    NotificationEvent,
    SMSProviderType,
)
from app.core.models.content import NotificationLog
from app.core.models.venues import Venue
from app.core.time import utc_now
from app.modules.notifications.hod_resolver import (
    list_all_hod_targets,
    normalize_e164_phone,
    resolve_staff_escalation_phones,
    resolve_venue_hod_target,
)
from app.modules.notifications.sms_formatter import (
    enforce_sms_160_limit,
    format_sms_message,
)
from app.workers.jobs.metrics import DLQ_LIST_KEY
from app.workers.jobs.sms_queue import (
    SMS_DRAIN_LOCK_KEY,
    SMS_FIFO_QUEUE_KEY,
    SMS_OTP_QUEUE_KEY,
    drain_sms_queue_job,
    enqueue_sms_delivery,
    get_sms_queue_status,
    sms_daily_count_key,
    sweep_queued_sms_job,
)
from tests.conftest import build_fake_adapters


class _StubLLMAdapter(LLMAdapter):
    def __init__(self, reply: str, delay_seconds: float = 0.0, raise_err: bool = False) -> None:
        self._reply = reply
        self._delay = delay_seconds
        self._raise = raise_err

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        _ = (system_prompt, user_prompt, max_tokens)
        if self._delay > 0:
            await asyncio.sleep(self._delay)
        if self._raise:
            raise RuntimeError("Grok API down")
        return LLMResponse(
            text=self._reply,
            input_tokens=20,
            output_tokens=15,
            model="grok-3-mini",
            provider="grok",
        )


class _FlakySMSAdapter(SMSAdapter):
    def __init__(self, fail_times: int) -> None:
        self.fail_times = fail_times
        self.calls = 0

    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult:
        _ = (phone, message, dlt_template_id)
        self.calls += 1
        if self.calls <= self.fail_times:
            raise RuntimeError(f"gateway timeout #{self.calls}")
        return SMSResult(message_id=f"ok_{self.calls}", provider="console", status="sent")


def _settings(**overrides: Any) -> Settings:
    defaults: dict[str, Any] = {
        "_env_file": None,
        "app_env": AppEnv.LOCAL,
        "sms_rate_limit_seconds": 0.0,
        "sms_max_chars": 160,
        "sms_daily_cap": 90,
    }
    defaults.update(overrides)
    return Settings(**defaults)


def test_enforce_sms_160_limit_sanitizes_markdown_emojis_rupee_and_truncates() -> None:
    raw = (
        "**Urgent** 🎉 [Pay Now](https://sjbit.edu.in/pay)\n"
        "Amount: ₹48,808 — “Main Auditorium” booking confirmed ✅ "
        + ("Extra details about stage lighting and campus gate entry " * 4)
    )
    out = enforce_sms_160_limit(raw, max_chars=160)
    assert len(out) <= 160
    assert "\n" not in out
    assert "**" not in out
    assert "🎉" not in out
    assert "✅" not in out
    assert "₹" not in out
    assert "Rs.48,808" in out
    assert "“" not in out and "”" not in out
    assert all(32 <= ord(ch) <= 126 for ch in out)


async def test_format_sms_message_llm_grounding_timeout_and_deterministic_roles() -> None:
    cfg = _settings()
    bundle = build_fake_adapters(cfg)
    facts = {
        "venue_short": "Main Auditorium",
        "status_label": "New Request",
        "event_title": "International Robotics & AI Symposium",
        "renter_or_org": "Bengaluru DeepTech Consortium Pvt Ltd",
        "date_ist": "15 Dec 09:00-17:00",
        "booking_ref": "VH-2026-0042",
        "amount": "₹48,808",
    }

    # 1. Valid LLM output -> used_llm=True, sanitized <= 160 chars
    bundle.registry.llm = _StubLLMAdapter(
        "[SJB] Main Auditorium: **New Request** - Robotics Symposium, 15 Dec 09:00-17:00, ₹48,808 [VH-2026-0042] 🎉"
    )
    res_llm = await format_sms_message(
        bundle.registry,
        cfg,
        recipient_role="hod",
        event=NotificationEvent.BOOKING_REQUESTED.value,
        facts=facts,
    )
    assert res_llm.used_llm is True
    assert res_llm.char_count == len(res_llm.text) <= 160
    assert "Rs.48,808" in res_llm.text
    assert "VH-2026-0042" in res_llm.text
    assert "**" not in res_llm.text

    # 2. Ungrounded LLM output (dropped both venue_short & booking_ref) -> deterministic fallback
    bundle.registry.llm = _StubLLMAdapter("Hello! Your campus event tomorrow is all set.")
    res_ungrounded = await format_sms_message(
        bundle.registry,
        cfg,
        recipient_role="hod",
        event=NotificationEvent.BOOKING_REQUESTED.value,
        facts=facts,
    )
    assert res_ungrounded.used_llm is False
    assert res_ungrounded.char_count <= 160
    assert "VH-2026-0042" in res_ungrounded.text

    # 3. LLM timeout (>3s) -> falls back cleanly
    bundle.registry.llm = _StubLLMAdapter("Slow response", delay_seconds=3.5)
    res_timeout = await format_sms_message(
        bundle.registry,
        cfg,
        recipient_role="hod",
        event=NotificationEvent.BOOKING_REQUESTED.value,
        facts=facts,
    )
    assert res_timeout.used_llm is False
    assert len(res_timeout.text) <= 160
    assert "VH-2026-0042" in res_timeout.text

    # 4. NoneLLMAdapter deterministic compaction for all 4 roles
    bundle.registry.llm = NoneLLMAdapter()
    for role in ("hod", "renter", "staff", "broadcast"):
        r = await format_sms_message(
            bundle.registry,
            cfg,
            recipient_role=role,
            event=NotificationEvent.APPROVED_PAY_NOW.value,
            facts={
                **facts,
                "title": "Campus Convocation Notice " * 3,
                "message": "Please vacate parking lot B before 7 AM tomorrow morning for VIP arrival. " * 4,
            },
        )
        assert r.used_llm is False
        assert 1 <= len(r.text) <= 160
        assert r.char_count == len(r.text)


async def test_hod_resolver_priority_e164_and_list_all(
    seeded_db: AsyncSession,
) -> None:
    assert normalize_e164_phone("98765 43210") == "+919876543210"
    assert normalize_e164_phone("098765-43210") == "+919876543210"
    assert normalize_e164_phone("+91 9876543210") == "+919876543210"
    assert normalize_e164_phone("123") is None

    cfg = _settings(
        hod_phone_cse="9845011111",
        hod_phone_auditorium="+919845022222",
        hod_phones_json=json.dumps({"custom-hall": {"phone": "9845033333", "name": "Custom HOD"}}),
        principal_phone="9845099999",
        admin_office_phone="+919845099999",  # duplicate -> deduplicated
    )

    # 1. venue.hod_phone wins over settings.hod_phone_*
    v_direct = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        description="CSE dept seminar hall",
        capacity=120,
        location_text="Block C",
        department_code="CSE",
        hod_name="Dr. Direct",
        hod_phone="9900112233",
        hod_email="hod.cse@sjbit.edu.in",
    )
    t1 = resolve_venue_hod_target(v_direct, cfg)
    assert t1 is not None
    assert t1.phone == "+919900112233"
    assert t1.name == "Dr. Direct"

    # 2. Fallback to settings.hod_phone_cse via slug/dept
    v_env = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        description="CSE dept seminar hall",
        capacity=120,
        location_text="Block C",
        department_code="CSE",
    )
    t2 = resolve_venue_hod_target(v_env, cfg)
    assert t2 is not None
    assert t2.phone == "+919845011111"

    # 3. Fallback to settings.hod_phones_json
    v_json = Venue(
        id=new_uuid7(),
        slug="custom-hall",
        name="Custom Hall",
        description="Custom",
        capacity=80,
        location_text="Block D",
    )
    t3 = resolve_venue_hod_target(v_json, cfg)
    assert t3 is not None
    assert t3.phone == "+919845033333"
    assert t3.name == "Custom HOD"

    seeded_db.add_all([v_env, v_json])
    await seeded_db.flush()

    all_targets = await list_all_hod_targets(seeded_db, cfg)
    phones = [t.phone for t in all_targets]
    assert "+919845011111" in phones
    assert "+919845022222" in phones
    assert "+919845033333" in phones
    assert len(phones) == len(set(phones))

    assert resolve_staff_escalation_phones(cfg) == ["+919845099999"]


async def test_sms_queue_fifo_priority_rate_limit_cap_retry_dlq_sweep_and_status(
    seeded_db: AsyncSession,
    redis_client: Redis,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    cfg = _settings(
        sms_provider=SMSProviderType.TERMUX,
        sms_webhook_url="http://100.91.58.10:8080/send-sms",
        sms_provider_api_key="termux-secret",
        sms_rate_limit_seconds=0.15,
        sms_daily_cap=2,
    )
    bundle = build_fake_adapters(cfg)
    console_sms = ConsoleSMSAdapter()
    bundle.registry.sms = console_sms

    # Create 3 queued SMS NotificationLog rows (2 FIFO + 1 priority OTP)
    log_fifo_1 = NotificationLog(
        id=new_uuid7(),
        event="broadcast",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000001",
        body="[SJB] FIFO 1",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    log_fifo_2 = NotificationLog(
        id=new_uuid7(),
        event="broadcast",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000002",
        body="[SJB] FIFO 2 (cap stops this)",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    log_otp = NotificationLog(
        id=new_uuid7(),
        event="otp",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000003",
        body="[SJB] OTP 123456",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add_all([log_fifo_1, log_fifo_2, log_otp])
    await seeded_db.commit()

    await enqueue_sms_delivery(
        redis_client, log_id=log_fifo_1.id, phone="+919800000001", message="[SJB] FIFO 1"
    )
    await enqueue_sms_delivery(
        redis_client, log_id=log_fifo_2.id, phone="+919800000002", message="[SJB] FIFO 2"
    )
    await enqueue_sms_delivery(
        redis_client,
        log_id=log_otp.id,
        phone="+919800000003",
        message="[SJB] OTP 123456",
        priority=True,
    )

    # Lock held -> drain exits immediately
    await redis_client.set(SMS_DRAIN_LOCK_KEY, "other-worker", ex=30)
    blocked_res = await drain_sms_queue_job(
        {}, db=seeded_db, redis=redis_client, adapters=bundle.registry, settings=cfg
    )
    assert blocked_res["sent"] == 0
    await redis_client.delete(SMS_DRAIN_LOCK_KEY)

    # Drain respects priority (OTP first), rate limit (>= 0.15s between 2 sends), and daily cap=2
    t0 = time.monotonic()
    res = await drain_sms_queue_job(
        {}, db=seeded_db, redis=redis_client, adapters=bundle.registry, settings=cfg
    )
    elapsed = time.monotonic() - t0
    assert res["sent"] == 2
    assert elapsed >= 0.12
    assert [m["phone"] for m in console_sms.sent_messages] == ["+919800000003", "+919800000001"]
    assert int(await redis_client.get(sms_daily_count_key()) or 0) == 2
    assert await redis_client.llen(SMS_FIFO_QUEUE_KEY) == 1  # log_fifo_2 kept for tomorrow

    await seeded_db.refresh(log_otp)
    await seeded_db.refresh(log_fifo_1)
    await seeded_db.refresh(log_fifo_2)
    assert log_otp.status == NotificationDeliveryStatus.SENT.value
    assert log_fifo_1.status == NotificationDeliveryStatus.SENT.value
    assert log_fifo_2.status == NotificationDeliveryStatus.QUEUED.value

    # Retry up to 3 attempts -> failed + dead-lettered
    await redis_client.delete(sms_daily_count_key())
    await redis_client.delete(SMS_FIFO_QUEUE_KEY)
    await redis_client.delete(SMS_OTP_QUEUE_KEY)
    flaky = _FlakySMSAdapter(fail_times=5)
    bundle.registry.sms = flaky
    cfg_fast = _settings(sms_rate_limit_seconds=0.0, sms_daily_cap=90)
    log_fail = NotificationLog(
        id=new_uuid7(),
        event="broadcast",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000099",
        body="[SJB] Retry test",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add(log_fail)
    await seeded_db.commit()
    await enqueue_sms_delivery(
        redis_client, log_id=log_fail.id, phone="+919800000099", message="[SJB] Retry test"
    )

    r1 = await drain_sms_queue_job(
        {}, db=seeded_db, redis=redis_client, adapters=bundle.registry, settings=cfg_fast
    )
    assert r1["requeued"] == 1
    r2 = await drain_sms_queue_job(
        {}, db=seeded_db, redis=redis_client, adapters=bundle.registry, settings=cfg_fast
    )
    assert r2["requeued"] == 1
    r3 = await drain_sms_queue_job(
        {}, db=seeded_db, redis=redis_client, adapters=bundle.registry, settings=cfg_fast
    )
    assert r3["failed"] == 1
    await seeded_db.refresh(log_fail)
    assert log_fail.status == NotificationDeliveryStatus.FAILED.value
    dlq = await redis_client.lrange(DLQ_LIST_KEY, 0, -1)
    assert any(str(log_fail.id) in item for item in dlq)

    # Stale sweep recovers queued SMS >60s old (skipping undo: rows)
    stale_sms = NotificationLog(
        id=new_uuid7(),
        event="booking_requested",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000077",
        body="[SJB] Stale queued",
        status=NotificationDeliveryStatus.QUEUED.value,
        created_at=utc_now() - timedelta(seconds=120),
    )
    undo_sms = NotificationLog(
        id=new_uuid7(),
        event="approved_pay_now",
        channel=NotificationChannel.SMS.value,
        recipient="+919800000078",
        body="[SJB] Undo pending",
        status=NotificationDeliveryStatus.QUEUED.value,
        provider_message_id="undo:tok123",
        created_at=utc_now() - timedelta(seconds=120),
    )
    seeded_db.add_all([stale_sms, undo_sms])
    await seeded_db.commit()

    recovered = await sweep_queued_sms_job({}, db=seeded_db, redis=redis_client, settings=cfg_fast)
    assert recovered >= 1
    fifo_items = await redis_client.lrange(SMS_FIFO_QUEUE_KEY, 0, -1)
    assert any(str(stale_sms.id) in item for item in fifo_items)
    assert not any(str(undo_sms.id) in item for item in fifo_items)

    # Gateway health probe in get_sms_queue_status
    health_calls: list[str] = []

    class _FakeHealthClient:
        def __init__(self, **_kwargs: object) -> None:
            pass

        async def __aenter__(self) -> "_FakeHealthClient":
            return self

        async def __aexit__(self, *args: object) -> None:
            return None

        async def get(self, url: str, *, headers: dict[str, str] | None = None) -> httpx.Response:
            _ = headers
            health_calls.append(url)
            return httpx.Response(200, json={"status": "ok"}, request=httpx.Request("GET", url))

    monkeypatch.setattr(httpx, "AsyncClient", _FakeHealthClient)
    status_out = await get_sms_queue_status(seeded_db, redis_client, cfg, limit=10)
    assert health_calls == ["http://100.91.58.10:8080/healthz"]
    assert status_out["provider"] == "termux"
    assert status_out["gateway_configured"] is True
    assert status_out["gateway_healthy"] is True
    assert status_out["pending_queue_depth"] >= 1
    assert len(status_out["recent_items"]) >= 4

    # Verify select import used cleanly
    _ = select
