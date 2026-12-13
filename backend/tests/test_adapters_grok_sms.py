"""Unit tests for Grok/Groq OpenAI-compatible LLM adapters, Termux/Webhook SMS adapter, and config constraints."""

from typing import Any

import httpx
import pytest
from pydantic import ValidationError

from app.adapters.llm import NoneLLMAdapter, OpenAILLMAdapter, build_llm_adapter
from app.adapters.sms import WebhookSMSAdapter, build_sms_adapter
from app.core.config import Settings
from app.core.enums import (
    AppEnv,
    AuthMode,
    EmailProviderType,
    LLMProviderType,
    PaymentProviderType,
    SMSProviderType,
    StorageProviderType,
)
from app.core.models.venues import Venue


class _FakeAsyncClient:
    """Minimal async context-manager replacement for httpx.AsyncClient."""

    def __init__(
        self,
        calls: list[dict[str, Any]],
        response_json: dict[str, Any],
        status_code: int = 200,
    ) -> None:
        self._calls = calls
        self._response_json = response_json
        self._status_code = status_code

    async def __aenter__(self) -> "_FakeAsyncClient":
        return self

    async def __aexit__(self, *args: object) -> None:
        return None

    async def post(
        self,
        url: str,
        *,
        headers: dict[str, str] | None = None,
        json: dict[str, Any] | None = None,
    ) -> httpx.Response:
        self._calls.append({"url": url, "headers": headers or {}, "json": json or {}})
        request = httpx.Request("POST", url)
        return httpx.Response(self._status_code, json=self._response_json, request=request)


def _base_settings(**overrides: Any) -> Settings:
    return Settings(_env_file=None, **overrides)


def _prod_base_kwargs(**overrides: Any) -> dict[str, Any]:
    data: dict[str, Any] = {
        "app_env": AppEnv.PRODUCTION,
        "debug": False,
        "secret_key": "a" * 32,
        "auth_mode": AuthMode.FIREBASE,
        "payment_provider": PaymentProviderType.RAZORPAY,
        "razorpay_key_id": "rzp_test_ValidKey123",
        "razorpay_key_secret": "valid_razorpay_secret_value",
        "razorpay_webhook_secret": "valid_webhook_secret_1234",
        "razorpay_demo_verify_fallback": False,
        "storage_provider": StorageProviderType.S3,
        "push_provider": "fcm",
        "email_provider": EmailProviderType.SENDGRID,
        "sms_provider": SMSProviderType.TERMUX,
        "sms_webhook_url": "http://100.64.0.10:8080/send-sms",
        "sms_provider_api_key": "termux-secret-key",
    }
    data.update(overrides)
    return data


async def test_build_llm_adapter_grok_and_groq_defaults(monkeypatch: pytest.MonkeyPatch) -> None:
    calls: list[dict[str, Any]] = []
    payload = {
        "choices": [{"message": {"content": "Venue recommendation ready."}}],
        "usage": {"prompt_tokens": 12, "completion_tokens": 8},
    }
    monkeypatch.setattr(
        httpx,
        "AsyncClient",
        lambda **kwargs: _FakeAsyncClient(calls, payload),
    )

    grok_settings = _base_settings(llm_provider=LLMProviderType.GROK, llm_api_key="xai-key")
    grok_adapter = build_llm_adapter(grok_settings)
    assert isinstance(grok_adapter, OpenAILLMAdapter)
    grok_res = await grok_adapter.complete(system_prompt="sys", user_prompt="usr", max_tokens=128)
    assert grok_res is not None
    assert grok_res.provider == "grok"
    assert grok_res.model == "grok-3-mini"
    assert grok_res.text == "Venue recommendation ready."
    assert grok_res.input_tokens == 12
    assert grok_res.output_tokens == 8

    groq_settings = _base_settings(llm_provider=LLMProviderType.GROQ, llm_api_key="gsk-key")
    groq_adapter = build_llm_adapter(groq_settings)
    assert isinstance(groq_adapter, OpenAILLMAdapter)
    groq_res = await groq_adapter.complete(system_prompt="sys", user_prompt="usr", max_tokens=256)
    assert groq_res is not None
    assert groq_res.provider == "groq"
    assert groq_res.model == "llama-3.3-70b-versatile"

    assert len(calls) == 2
    assert calls[0]["url"] == "https://api.x.ai/v1/chat/completions"
    assert calls[0]["headers"] == {"Authorization": "Bearer xai-key"}
    assert calls[0]["json"]["model"] == "grok-3-mini"
    assert calls[1]["url"] == "https://api.groq.com/openai/v1/chat/completions"
    assert calls[1]["headers"] == {"Authorization": "Bearer gsk-key"}
    assert calls[1]["json"]["model"] == "llama-3.3-70b-versatile"


async def test_build_llm_adapter_respects_llm_base_url_override(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    calls: list[dict[str, Any]] = []
    payload = {
        "choices": [{"message": {"content": "ok"}}],
        "usage": {"prompt_tokens": 5, "completion_tokens": 2},
    }
    monkeypatch.setattr(
        httpx,
        "AsyncClient",
        lambda **kwargs: _FakeAsyncClient(calls, payload),
    )

    settings = _base_settings(
        llm_provider=LLMProviderType.GROK,
        llm_api_key="xai-key",
        llm_model="grok-3",
        llm_base_url="  https://llm-proxy.internal/v1/chat/completions  ",
    )
    adapter = build_llm_adapter(settings)
    res = await adapter.complete(system_prompt="s", user_prompt="u")
    assert res is not None
    assert res.model == "grok-3"
    assert res.provider == "grok"
    assert calls[0]["url"] == "https://llm-proxy.internal/v1/chat/completions"


def test_build_llm_adapter_returns_none_without_key() -> None:
    adapter = build_llm_adapter(_base_settings(llm_provider=LLMProviderType.GROQ, llm_api_key=""))
    assert isinstance(adapter, NoneLLMAdapter)


async def test_webhook_and_termux_sms_adapters(monkeypatch: pytest.MonkeyPatch) -> None:
    calls: list[dict[str, Any]] = []
    monkeypatch.setattr(
        httpx,
        "AsyncClient",
        lambda **kwargs: _FakeAsyncClient(calls, {"status": "sent", "message_id": "termux_abc123"}),
    )

    termux_settings = _base_settings(
        sms_provider=SMSProviderType.TERMUX,
        sms_webhook_url="http://100.91.58.10:8080/send-sms",
        sms_provider_api_key="super-secret-termux-key",
        sms_webhook_sim_slot=1,
    )
    adapter = build_sms_adapter(termux_settings)
    assert isinstance(adapter, WebhookSMSAdapter)

    result = await adapter.send_sms("+919876543210", "Booking approved")
    assert result.message_id == "termux_abc123"
    assert result.provider == "termux"
    assert result.status == "sent"
    assert calls == [
        {
            "url": "http://100.91.58.10:8080/send-sms",
            "headers": {
                "Content-Type": "application/json",
                "x-api-key": "super-secret-termux-key",
            },
            "json": {
                "phone": "+919876543210",
                "message": "Booking approved",
                "sim_slot": 1,
            },
        }
    ]

    webhook_adapter = build_sms_adapter(
        _base_settings(
            sms_provider=SMSProviderType.WEBHOOK,
            sms_webhook_url="https://relay.example.com/sms",
            sms_provider_api_key="wh-key",
        )
    )
    assert isinstance(webhook_adapter, WebhookSMSAdapter)
    wh_res = await webhook_adapter.send_sms("+919876543210", "Hello")
    assert wh_res.provider == "webhook"
    assert wh_res.status == "sent"


async def test_webhook_sms_adapter_empty_url_raises_runtime_error() -> None:
    adapter = WebhookSMSAdapter("", "secret-key")
    with pytest.raises(RuntimeError, match="SMS_WEBHOOK_URL is not configured"):
        await adapter.send_sms("+919876543210", "Test")


@pytest.mark.parametrize("provider", [SMSProviderType.WEBHOOK, SMSProviderType.TERMUX])
def test_settings_production_constraints_for_webhook_sms(provider: SMSProviderType) -> None:
    valid = _base_settings(**_prod_base_kwargs(sms_provider=provider))
    assert valid.sms_provider == provider

    with pytest.raises(ValidationError, match="SMS_WEBHOOK_URL"):
        _base_settings(**_prod_base_kwargs(sms_provider=provider, sms_webhook_url="   "))

    with pytest.raises(ValidationError, match="SMS_PROVIDER_API_KEY"):
        _base_settings(**_prod_base_kwargs(sms_provider=provider, sms_provider_api_key="   "))


def test_settings_defaults_and_venue_hod_columns(monkeypatch: pytest.MonkeyPatch) -> None:
    for var in (
        "LLM_BASE_URL",
        "SMS_WEBHOOK_URL",
        "SMS_WEBHOOK_SIM_SLOT",
        "SMS_RATE_LIMIT_SECONDS",
        "SMS_MAX_CHARS",
        "SMS_DAILY_CAP",
        "HOD_PHONE_CSE",
        "HOD_PHONE_AUDITORIUM",
        "HOD_PHONE_GALLERY",
        "HOD_PHONE_DEPT_SEMINAR",
        "HOD_PHONE_STADIUM",
        "HOD_PHONE_BOARD_ROOM",
        "PRINCIPAL_PHONE",
        "ADMIN_OFFICE_PHONE",
        "HOD_PHONES_JSON",
    ):
        monkeypatch.delenv(var, raising=False)
    settings = _base_settings()
    assert settings.llm_base_url == ""
    assert settings.sms_webhook_url == ""
    assert settings.sms_webhook_sim_slot == 0
    assert settings.sms_rate_limit_seconds == 3.0
    assert settings.sms_max_chars == 160
    assert settings.sms_daily_cap == 90
    assert settings.hod_phone_cse == ""
    assert settings.hod_phone_auditorium == ""
    assert settings.hod_phone_gallery == ""
    assert settings.hod_phone_dept_seminar == ""
    assert settings.hod_phone_stadium == ""
    assert settings.hod_phone_board_room == ""
    assert settings.principal_phone == ""
    assert settings.admin_office_phone == ""
    assert settings.hod_phones_json == "{}"

    for col in ("department_code", "hod_name", "hod_phone", "hod_email"):
        assert col in Venue.__table__.columns


async def test_phone_otp_normalizes_indian_number_sends_sms_and_logs_redacted(
    seeded_db,
    redis_client,
    test_settings: Settings,
    fake_adapters,
) -> None:
    from sqlalchemy import select

    from app.core.enums import NotificationChannel, NotificationDeliveryStatus, RenterType
    from app.core.models.content import NotificationLog
    from app.modules.auth import service as auth_service
    from app.workers.jobs.sms_queue import sms_daily_count_key

    await auth_service.request_phone_otp(
        redis_client,
        fake_adapters.registry,
        phone="9845098765",
        client_ip="127.0.0.1",
        db=seeded_db,
        settings=test_settings,
    )

    assert len(fake_adapters.sms.sent_messages) == 1
    sent_sms = fake_adapters.sms.sent_messages[-1]
    assert sent_sms["phone"] == "+919845098765"
    assert "OTP is " in str(sent_sms["message"])
    otp_code = str(sent_sms["message"]).split("OTP is ")[1].split(".")[0]

    # Daily counter updated and NotificationLog stores redacted message (no plaintext OTP)
    assert int(await redis_client.get(sms_daily_count_key()) or 0) == 1
    row = (
        await seeded_db.execute(
            select(NotificationLog).where(
                NotificationLog.event == "phone_otp",
                NotificationLog.recipient == "+919845098765",
            )
        )
    ).scalar_one()
    assert row.channel == NotificationChannel.SMS.value
    assert row.status == NotificationDeliveryStatus.SENT.value
    assert otp_code not in row.body
    assert "******" in row.body

    session = await auth_service.verify_phone_otp(
        seeded_db,
        redis_client,
        test_settings,
        phone="9845098765",
        code=otp_code,
        name="Campus Renter",
        renter_type=RenterType.EXTERNAL_INDIVIDUAL,
        user_agent="pytest",
        client_ip="127.0.0.1",
    )
    assert session.access_token
    assert session.user.phone == "+919845098765"
