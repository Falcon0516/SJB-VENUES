"""Tests for outbound WebSocket SMS relay (`ws_relay`), instant Phone OTP dispatch,
and queue status.
"""

import asyncio
from contextlib import suppress
from typing import Any

import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.testclient import TestClient

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.enums import (
    AppEnv,
    NotificationChannel,
    NotificationDeliveryStatus,
    SMSProviderType,
)
from app.core.models.content import NotificationLog
from app.main import create_app
from app.modules.auth import service as auth_service
from app.modules.notifications.sms_gateway_ws import handle_sms_gateway_ws
from app.workers.jobs.sms_queue import (
    SMS_WS_ONLINE_KEY,
    enqueue_sms_delivery,
    get_sms_queue_status,
)
from tests.conftest import FakeAdapterBundle


def test_settings_production_allows_ws_relay_without_webhook_url() -> None:
    from app.core.enums import AuthMode, EmailProviderType, PaymentProviderType, StorageProviderType

    cfg = Settings(
        _env_file=None,
        app_env=AppEnv.PRODUCTION,
        debug=False,
        secret_key="a" * 32,
        auth_mode=AuthMode.FIREBASE,
        payment_provider=PaymentProviderType.RAZORPAY,
        razorpay_key_id="rzp_test_ValidKey123",
        razorpay_key_secret="valid_secret_value",
        razorpay_webhook_secret="valid_wh_secret_1234",
        razorpay_demo_verify_fallback=False,
        storage_provider=StorageProviderType.S3,
        push_provider="fcm",
        email_provider=EmailProviderType.SENDGRID,
        sms_provider=SMSProviderType.WS_RELAY,
        sms_provider_api_key="ws-secret-key",
        sms_webhook_url="",
    )
    assert cfg.sms_provider == SMSProviderType.WS_RELAY


async def test_ws_relay_drains_otp_and_fifo_and_reports_connected(
    seeded_db: AsyncSession,
    redis_client: Any,
    test_settings: Settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    ws_settings = test_settings.model_copy(
        update={
            "sms_provider": SMSProviderType.WS_RELAY,
            "sms_provider_api_key": "relay-secret-123",
            "sms_rate_limit_seconds": 0.0,
        }
    )

    class _FakeWebSocket:
        def __init__(self) -> None:
            self.headers = {"x-api-key": "relay-secret-123"}
            self.query_params = {"device": "pixel-termux"}
            self.accepted = False
            self.closed_code: int | None = None
            self.sent: list[dict[str, Any]] = []
            self._incoming: asyncio.Queue[dict[str, Any]] = asyncio.Queue()
            self._incoming.put_nowait(
                {"type": "heartbeat", "termux_sms_send_available": True}
            )

        async def accept(self) -> None:
            self.accepted = True

        async def close(self, code: int = 1000, reason: str = "") -> None:
            _ = reason
            self.closed_code = code

        async def send_json(self, data: dict[str, Any]) -> None:
            self.sent.append(data)
            if data.get("type") == "send_sms":
                await self._incoming.put(
                    {
                        "type": "sms_result",
                        "job_id": data["job_id"],
                        "ok": True,
                        "message_id": f"termux_{data['job_id'][:6]}",
                    }
                )

        async def receive_json(self) -> dict[str, Any]:
            return await self._incoming.get()

    from contextlib import asynccontextmanager

    @asynccontextmanager
    async def _test_session_ctx():
        yield seeded_db

    ws = _FakeWebSocket()
    # Pre-queue one FIFO HOD alert before connecting
    hod_log = NotificationLog(
        user_id=None,
        booking_id=None,
        event="approved_pay_now",
        channel=NotificationChannel.SMS.value,
        recipient="+919845011111",
        subject="CSE HOD",
        body="[SJB] CSC Seminar Hall approved by Principal.",
        status=NotificationDeliveryStatus.QUEUED.value,
    )
    seeded_db.add(hod_log)
    await seeded_db.flush()
    await enqueue_sms_delivery(
        redis_client,
        log_id=hod_log.id,
        phone="+919845011111",
        message=hod_log.body,
        recipient_label="CSE HOD",
        priority=False,
    )

    ws_task = asyncio.create_task(
        handle_sms_gateway_ws(
            ws,  # type: ignore[arg-type]
            redis=redis_client,
            settings=ws_settings,
            session_factory=_test_session_ctx,
        )
    )
    try:
        # Wait until heartbeat sets Redis online flag and FIFO item drains
        for _ in range(30):
            if await redis_client.get(SMS_WS_ONLINE_KEY) and any(
                m.get("type") == "send_sms" for m in ws.sent
            ):
                break
            await asyncio.sleep(0.05)

        assert ws.accepted is True
        assert any(
            m.get("type") == "send_sms" and m.get("phone") == "+919845011111"
            for m in ws.sent
        )

        # Status endpoint reports ws_connected
        queue_status = await get_sms_queue_status(seeded_db, redis_client, ws_settings)
        assert queue_status["gateway_healthy"] is True
        assert queue_status["gateway_status"] == "ws_connected"

        # Now request an OTP while the WS relay is live -> sent instantaneously over WS
        await auth_service.request_phone_otp(
            redis_client,
            fake_adapters.registry,
            phone="9845022222",
            client_ip="127.0.0.1",
            db=seeded_db,
            settings=ws_settings,
        )
        assert any(
            m.get("type") == "send_sms"
            and m.get("phone") == "+919845022222"
            and "OTP is " in str(m.get("message"))
            for m in ws.sent
        )
        otp_log = (
            await seeded_db.execute(
                select(NotificationLog).where(
                    NotificationLog.event == "phone_otp",
                    NotificationLog.recipient == "+919845022222",
                )
            )
        ).scalar_one()
        assert otp_log.status == NotificationDeliveryStatus.SENT.value
        assert "******" in otp_log.body
    finally:
        from fastapi import WebSocketDisconnect

        await ws._incoming.put({"type": "noop"})
        ws_task.cancel()
        with suppress(asyncio.CancelledError, WebSocketDisconnect):
            await ws_task


def test_ws_endpoint_rejects_bad_key_on_router(test_settings: Settings) -> None:
    ws_settings = test_settings.model_copy(
        update={
            "sms_provider": SMSProviderType.WS_RELAY,
            "sms_provider_api_key": "correct-key",
        }
    )
    from starlette.websockets import WebSocketDisconnect

    app = create_app(ws_settings)
    with (
        TestClient(app) as client,
        pytest.raises(WebSocketDisconnect),
        client.websocket_connect("/api/v1/sms-gateway/ws?key=wrong-key"),
    ):
        pass


# Unused import guard
_ = AdapterRegistry
