"""Unit tests for Razorpay configuration guards, masking, and startup safety checks."""

import pytest

from app.adapters.payment_provider import build_payment_provider
from app.core.config import Settings, mask_razorpay_key_id, validate_razorpay_config
from app.core.enums import (
    AppEnv,
    AuthMode,
    EmailProviderType,
    PaymentProviderType,
    SMSProviderType,
    StorageProviderType,
)


def _razorpay_settings(**overrides: object) -> Settings:
    base: dict[str, object] = {
        "_env_file": None,
        "app_env": AppEnv.LOCAL,
        "debug": False,
        "secret_key": "unit-test-app-secret-key-at-least-32-chars",
        "database_url": "postgresql+asyncpg://u:p@localhost:5432/sjb",
        "redis_url": "redis://localhost:6379/0",
        "allowed_origins": ["http://localhost:3000"],
        "auth_mode": AuthMode.FIREBASE,
        "sms_provider": SMSProviderType.MSG91,
        "email_provider": EmailProviderType.SENDGRID,
        "storage_provider": StorageProviderType.S3,
        "push_provider": "fcm",
        "payment_provider": PaymentProviderType.RAZORPAY,
        "razorpay_key_id": "rzp_test_demo01",
        "razorpay_key_secret": "unit_key_secret_98765",
        "razorpay_webhook_secret": "unit_webhook_secret_12345",
        "razorpay_demo_verify_fallback": False,
    }
    base.update(overrides)
    return Settings(**base)  # type: ignore[arg-type]


def test_mock_provider_mode_allows_local_mock_defaults() -> None:
    settings = Settings(
        _env_file=None,
        app_env=AppEnv.LOCAL,
        payment_provider=PaymentProviderType.MOCK,
    )
    assert validate_razorpay_config(settings) == "mock"
    assert settings.razorpay_mode == "mock"
    assert settings.masked_razorpay_key_id == "MOCK"
    assert settings.effective_demo_verify_fallback is False
    assert "provider=mock mode=MOCK key=MOCK webhook_secret=MOCK" in settings.payment_summary_line()


@pytest.mark.parametrize(
    ("field", "bad_value"),
    [
        ("razorpay_key_id", ""),
        ("razorpay_key_id", "rzp_test_REPLACE_ME"),
        ("razorpay_key_id", "invalid_prefix_12345"),
        ("razorpay_key_id", "rzp_test_bad-hyphen"),
        ("razorpay_key_secret", ""),
        ("razorpay_key_secret", "REPLACE_ME"),
        ("razorpay_key_secret", "razorpay_key_secret_local_mock"),
        ("razorpay_webhook_secret", ""),
        ("razorpay_webhook_secret", "REPLACE_ME"),
        ("razorpay_webhook_secret", "short_secret"),
        ("razorpay_webhook_secret", "unit_key_secret_98765"),
    ],
)
def test_razorpay_provider_rejects_invalid_or_placeholder_credentials(
    field: str, bad_value: str
) -> None:
    with pytest.raises(ValueError) as exc_info:
        _razorpay_settings(**{field: bad_value})
    if bad_value and len(bad_value) > 4:
        assert bad_value not in str(exc_info.value)

    constructed = _razorpay_settings().model_copy(update={field: bad_value})
    with pytest.raises(ValueError):
        validate_razorpay_config(constructed)


def test_live_keys_forbidden_in_local_and_staging_but_allowed_in_production() -> None:
    live_key = f"{'rzp'}_live_unit0001"
    for env in (AppEnv.LOCAL, AppEnv.STAGING):
        with pytest.raises(ValueError, match="forbidden"):
            _razorpay_settings(app_env=env, razorpay_key_id=live_key)

        constructed = _razorpay_settings(app_env=env).model_copy(
            update={"razorpay_key_id": live_key}
        )
        with pytest.raises(ValueError, match="forbidden"):
            validate_razorpay_config(constructed)

    prod_live = _razorpay_settings(
        app_env=AppEnv.PRODUCTION,
        razorpay_key_id=live_key,
        razorpay_demo_verify_fallback=False,
    )
    assert validate_razorpay_config(prod_live) == "live"
    assert prod_live.razorpay_mode == "live"
    assert prod_live.effective_demo_verify_fallback is False


def test_test_keys_allowed_in_production_for_public_demo_with_summary_masking() -> None:
    settings = _razorpay_settings(
        app_env=AppEnv.PRODUCTION,
        razorpay_key_id="rzp_test_demo9988",
        razorpay_demo_verify_fallback=False,
    )
    assert validate_razorpay_config(settings) == "test"
    provider = build_payment_provider(settings)
    assert provider is not None

    summary = settings.payment_summary_line()
    assert "provider=razorpay" in summary
    assert "mode=TEST" in summary
    assert "****9988" in summary
    assert "rzp_test_demo9988" not in summary
    assert settings.razorpay_key_secret not in summary
    assert settings.razorpay_webhook_secret not in summary


def test_demo_verify_fallback_rejected_in_production_and_live_mode() -> None:
    with pytest.raises(ValueError, match="RAZORPAY_DEMO_VERIFY_FALLBACK"):
        _razorpay_settings(
            app_env=AppEnv.PRODUCTION,
            razorpay_demo_verify_fallback=True,
        )

    live_key = f"{'rzp'}_live_unit0002"
    with pytest.raises(ValueError, match="RAZORPAY_DEMO_VERIFY_FALLBACK"):
        _razorpay_settings(
            app_env=AppEnv.PRODUCTION,
            razorpay_key_id=live_key,
            razorpay_demo_verify_fallback=True,
        )

    constructed_prod = _razorpay_settings(app_env=AppEnv.PRODUCTION).model_copy(
        update={"razorpay_demo_verify_fallback": True}
    )
    with pytest.raises(ValueError, match="RAZORPAY_DEMO_VERIFY_FALLBACK"):
        validate_razorpay_config(constructed_prod)

    local_test = _razorpay_settings(
        app_env=AppEnv.LOCAL,
        razorpay_demo_verify_fallback=True,
    )
    assert validate_razorpay_config(local_test) == "test"
    assert local_test.effective_demo_verify_fallback is True


def test_mask_razorpay_key_id_never_returns_raw_key() -> None:
    masked = mask_razorpay_key_id("rzp_test_demo7890")
    assert "****7890" in masked
    assert "demo7890" not in masked
    assert mask_razorpay_key_id("") == "UNSET"
