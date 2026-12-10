"""Unit tests for core primitives: money, time, security, pagination, config, logging, adapters."""

from datetime import UTC, datetime
from decimal import Decimal

import pytest
from pydantic import ValidationError

from app.adapters.auth_provider import DevAuthProvider
from app.adapters.llm import NoneLLMAdapter
from app.adapters.payment_provider import MockPaymentProvider
from app.adapters.sms import ConsoleSMSAdapter
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import (
    AppEnv,
    AuthMode,
    ErrorCode,
    PaymentProviderType,
    SMSProviderType,
    StorageProviderType,
)
from app.core.errors import AppError
from app.core.logging import redact_sensitive
from app.core.money import (
    amount_in_words_inr,
    format_inr,
    round_nearest_rupee_paise,
    to_paise,
)
from app.core.pagination import decode_cursor, encode_cursor
from app.core.security import (
    build_totp_provisioning_uri,
    create_access_token,
    decode_jwt,
    decrypt_secret,
    encrypt_secret,
    generate_qr_data_uri,
    generate_recovery_codes,
    generate_totp_secret,
    hash_otp,
    hash_password,
    validate_password_strength,
    verify_otp_hash,
    verify_password,
    verify_totp_code,
)
from app.core.time import build_tstzrange_bounds, financial_year_label, to_ist


def test_money_formatting_and_indian_grouping() -> None:
    assert to_paise(Decimal("37125.50")) == 3_712_550
    assert to_paise("124500") == 12_450_000
    with pytest.raises(TypeError):
        to_paise(100.5)  # type: ignore[arg-type]

    assert format_inr(12_450_000) == "₹1,24,500"
    assert format_inr(668_250) == "₹6,682.50"
    assert format_inr(-500_000, symbol="Rs ") == "-Rs 5,000"
    assert round_nearest_rupee_paise(668_250) == 668_300
    assert round_nearest_rupee_paise(668_249) == 668_200

    assert amount_in_words_inr(4_380_800) == "Rupees Forty-Three Thousand Eight Hundred and Eight Only"
    assert (
        amount_in_words_inr(3_712_550)
        == "Rupees Thirty-Seven Thousand One Hundred and Twenty-Five and Fifty Paise Only"
    )
    assert amount_in_words_inr(10_000_000) == "Rupees One Lakh Only"
    assert amount_in_words_inr(1_000_000_000) == "Rupees One Crore Only"


def test_time_helpers_and_financial_year() -> None:
    utc_dt = datetime(2026, 4, 15, 4, 30, tzinfo=UTC)
    ist_dt = to_ist(utc_dt)
    assert ist_dt.hour == 10
    assert ist_dt.minute == 0

    lower, upper = build_tstzrange_bounds(utc_dt, datetime(2026, 4, 15, 7, 30, tzinfo=UTC), 30)
    assert lower == datetime(2026, 4, 15, 4, 0, tzinfo=UTC)
    assert upper == datetime(2026, 4, 15, 8, 0, tzinfo=UTC)

    assert financial_year_label(datetime(2026, 4, 1, 0, 0, tzinfo=UTC)) == "2026-27"
    assert financial_year_label(datetime(2026, 3, 30, 12, 0, tzinfo=UTC)) == "2025-26"


def test_security_hashing_jwt_and_totp() -> None:
    with pytest.raises(AppError) as exc_info:
        validate_password_strength("weak")
    assert exc_info.value.code == ErrorCode.VALIDATION_ERROR

    pw_hash = hash_password("StrongPass@2026")
    assert verify_password("StrongPass@2026", pw_hash)
    assert not verify_password("WrongPass@2026", pw_hash)

    otp_h = hash_otp("482910", "email:user@example.com")
    assert verify_otp_hash("482910", "email:user@example.com", otp_h)
    assert not verify_otp_hash("000000", "email:user@example.com", otp_h)

    uid = new_uuid7()
    token, _ = create_access_token(uid, "renter")
    claims = decode_jwt(token, expected_type="access")
    assert claims["sub"] == str(uid)

    secret = generate_totp_secret()
    enc = encrypt_secret(secret)
    assert decrypt_secret(enc) == secret
    uri = build_totp_provisioning_uri(secret, "staff@sjbit.local")
    assert "otpauth://totp/" in uri
    assert generate_qr_data_uri(uri).startswith("data:image/png;base64,")

    import pyotp

    assert verify_totp_code(secret, pyotp.TOTP(secret).now())
    raw_codes, hashed_codes = generate_recovery_codes(8)
    assert len(raw_codes) == 8 and len(hashed_codes) == 8


def test_pagination_cursor_roundtrip() -> None:
    encoded = encode_cursor({"created_at": "2026-12-10T00:00:00+00:00", "id": "abc"})
    assert decode_cursor(encoded) == {"created_at": "2026-12-10T00:00:00+00:00", "id": "abc"}
    with pytest.raises(AppError) as exc:
        decode_cursor("not-valid-base64!!!")
    assert exc.value.code == ErrorCode.VALIDATION_ERROR


def test_production_config_refuses_dev_adapters() -> None:
    valid_prod_kwargs = {
        "app_env": AppEnv.PRODUCTION,
        "debug": False,
        "secret_key": "a-very-strong-production-secret-key-at-least-32-chars",
        "auth_mode": AuthMode.FIREBASE,
        "payment_provider": PaymentProviderType.RAZORPAY,
        "sms_provider": SMSProviderType.MSG91,
        "storage_provider": StorageProviderType.S3,
        "push_provider": "fcm",
        "smtp_host": "smtp.sendgrid.net",
    }
    prod = Settings(**valid_prod_kwargs)
    assert prod.app_env == AppEnv.PRODUCTION

    for bad_override in [
        {"auth_mode": AuthMode.DEV},
        {"payment_provider": PaymentProviderType.MOCK},
        {"sms_provider": SMSProviderType.CONSOLE},
        {"storage_provider": StorageProviderType.MINIO},
        {"push_provider": "log"},
        {"debug": True},
        {"secret_key": "short"},
    ]:
        with pytest.raises(ValidationError):
            Settings(**{**valid_prod_kwargs, **bad_override})


def test_settings_parses_csv_allowed_origins(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("ALLOWED_ORIGINS", "http://localhost:3000, http://10.0.2.2:8000")
    s = Settings()
    assert s.allowed_origins == ["http://localhost:3000", "http://10.0.2.2:8000"]


def test_logging_redaction() -> None:
    cleaned = redact_sensitive(
        {
            "email": "user@example.com",
            "password": "Secret123",
            "nested": {"otp_code": "123456", "safe": "ok"},
            "refresh_token": "tok_abc",
        }
    )
    assert cleaned["email"] == "user@example.com"
    assert cleaned["password"] == "[REDACTED]"
    assert cleaned["nested"]["otp_code"] == "[REDACTED]"
    assert cleaned["nested"]["safe"] == "ok"
    assert cleaned["refresh_token"] == "[REDACTED]"


async def test_dev_adapters_behave_deterministically() -> None:
    auth = DevAuthProvider("secret")
    tok = auth.sign_dev_token("google", "renter.org@example.com")
    ident = await auth.verify_id_token(tok)
    assert ident.email == "renter.org@example.com"
    assert ident.provider == "google"

    pay = MockPaymentProvider("key_sec", "wh_sec")
    order = await pay.create_order(amount_paise=100_000, receipt="rcpt_1")
    sig = pay.sign_payment(order.order_id, "pay_mock_1")
    assert pay.verify_payment_signature(order_id=order.order_id, payment_id="pay_mock_1", signature=sig)
    assert not pay.verify_payment_signature(
        order_id=order.order_id, payment_id="pay_mock_1", signature="tampered"
    )
    body = b'{"event":"payment.captured"}'
    wh_sig = pay.sign_webhook(body)
    assert pay.verify_webhook_signature(body=body, signature=wh_sig)
    refund = await pay.create_refund(payment_id="pay_mock_1", amount_paise=50_000)
    assert refund.status == "processed"

    sms = ConsoleSMSAdapter()
    sms_res = await sms.send_sms("+919900000001", "Hello", dlt_template_id="DLT123")
    assert sms_res.status == "sent"
    assert sms.sent_messages[-1]["dlt_template_id"] == "DLT123"

    llm = NoneLLMAdapter()
    assert await llm.complete(system_prompt="sys", user_prompt="usr") is None


async def test_openapi_export_and_worker_smoke(tmp_path) -> None:
    import json
    from collections import Counter

    from fastapi.routing import APIRoute

    from app.core.openapi import export_openapi_schema
    from app.main import create_app
    from app.workers.worker import WorkerSettings, heartbeat

    out = export_openapi_schema(tmp_path / "openapi.json")
    assert out.exists()
    spec = json.loads(out.read_text(encoding="utf-8"))
    paths = spec["paths"]
    assert "/healthz" in paths
    assert "/readyz" in paths
    assert "/api/v1/auth/login" in paths
    assert "/api/v1/staff/me" in paths
    assert "/api/v1/admin/settings/{key}" in paths
    assert "/api/v1/admin/audit" in paths
    assert "/api/v1/admin/audit/export" in paths
    assert "/api/v1/admin/jobs" in paths
    assert "/api/v1/venues/{venue_id}/availability" in paths
    assert "/api/v1/bookings/holds" in paths
    assert "/api/v1/payments/orders" in paths

    app = create_app()
    counts: Counter[tuple[str, str]] = Counter()
    for route in app.routes:
        if isinstance(route, APIRoute):
            for method in route.methods or set():
                if method not in {"HEAD", "OPTIONS"}:
                    counts[(method, route.path)] += 1
    assert not {k: v for k, v in counts.items() if v > 1}

    assert await heartbeat({}) == "ok"
    fn_names = [fn.name for fn in WorkerSettings.functions]
    assert len(fn_names) == len(set(fn_names))
    for expected_fn in (
        "heartbeat",
        "expire_holds",
        "deliver_delayed_booking_notification",
        "process_media_job",
        "reconcile_pending_payments_job",
        "generate_invoice_pdf_job",
        "dispatch_notification_job",
        "process_venue_media_variants_job",
        "generate_report_export_job",
        "run_retention_cleanup_job",
        "sweep_webhook_retries_job",
    ):
        assert expected_fn in fn_names
    assert any(fn.coroutine is heartbeat for fn in WorkerSettings.functions)
    cron_names = [job.name for job in WorkerSettings.cron_jobs]
    assert len(cron_names) == len(set(cron_names))
    assert any("expire_holds" in name for name in cron_names)
    assert any("run_retention_cleanup_job" in name for name in cron_names)
    assert any("sweep_pending_notifications_job" in name for name in cron_names)
    assert any("sweep_webhook_retries_job" in name for name in cron_names)


async def test_event_bus_and_s3_presigner(test_settings: Settings) -> None:
    from app.adapters.storage import S3StorageAdapter
    from app.core.events import DomainEvent, EventBus

    bus = EventBus()
    received: list[str] = []

    async def _good_handler(ev: DomainEvent) -> None:
        received.append(f"{ev.name}:{ev.payload['k']}")

    async def _bad_handler(_ev: DomainEvent) -> None:
        raise RuntimeError("boom")

    bus.subscribe("booking.created", _bad_handler)
    bus.subscribe("booking.created", _good_handler)
    bus.subscribe("*", _good_handler)
    await bus.publish(DomainEvent(name="booking.created", payload={"k": "v1"}))
    assert received == ["booking.created:v1", "booking.created:v1"]

    s3 = S3StorageAdapter(test_settings)
    presigned = await s3.presign_put(
        bucket="public-media", key="venues/auditorium/hero.webp", content_type="image/webp"
    )
    assert "http://localhost:9000/" in presigned.upload_url
    assert presigned.public_url == "http://localhost:9000/public-media/venues/auditorium/hero.webp"
    signed_get = await s3.presign_get(bucket="private-docs", key="docs/id.pdf")
    assert "http://localhost:9000/" in signed_get
