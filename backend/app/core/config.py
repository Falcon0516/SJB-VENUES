"""Application settings loaded from environment variables."""

import json
import logging
import re
from functools import lru_cache
from typing import Annotated, Any

from pydantic import Field, field_validator, model_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

from app.core.enums import (
    AppEnv,
    AuthMode,
    EmailProviderType,
    LLMProviderType,
    PaymentProviderType,
    SMSProviderType,
    StorageProviderType,
)

DEFAULT_DEV_SECRET = "local-dev-secret-key-change-in-production-minimum-32-bytes"
_RAZORPAY_KEY_ID_RE = re.compile(r"^rzp_(test|live)_[A-Za-z0-9]+$")
_MIN_WEBHOOK_SECRET_LEN = 16
_config_logger = logging.getLogger("app.core.config")


def mask_razorpay_key_id(key_id: str) -> str:
    """Return a masked Razorpay key ID (e.g. rzp_test_****abcd) safe for logs."""
    cleaned = key_id.strip()
    if not cleaned:
        return "UNSET"
    match = _RAZORPAY_KEY_ID_RE.match(cleaned)
    if match:
        prefix = f"rzp_{match.group(1)}_"
        tail = cleaned[-4:] if len(cleaned) >= 4 else cleaned
        return f"{prefix}****{tail}"
    if len(cleaned) <= 4:
        return "****"
    return f"****{cleaned[-4:]}"


def _is_placeholder_secret(value: str) -> bool:
    cleaned = value.strip()
    return (
        not cleaned
        or "REPLACE_ME" in cleaned.upper()
        or cleaned.endswith("_local_mock")
    )


def _parse_csv_or_json_list(v: Any) -> list[str]:
    if isinstance(v, str):
        stripped = v.strip()
        if not stripped:
            return []
        if stripped.startswith("["):
            parsed = json.loads(stripped)
            if isinstance(parsed, list):
                return [str(item).strip() for item in parsed if str(item).strip()]
        return [item.strip() for item in stripped.split(",") if item.strip()]
    if isinstance(v, list):
        return [str(item).strip() for item in v if str(item).strip()]
    return []


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    app_env: AppEnv = AppEnv.LOCAL
    app_name: str = "SJB Venue Hub"
    api_prefix: str = "/api/v1"
    public_base_url: str = "http://100.91.58.36:8000"
    debug: bool = True

    secret_key: str = DEFAULT_DEV_SECRET
    encryption_key: str = ""
    jwt_access_ttl_min: int = Field(default=15, ge=1, le=1440)
    jwt_refresh_ttl_days: int = Field(default=30, ge=1, le=365)
    staff_totp_issuer: str = "SJB Venue Hub"

    allowed_origins: Annotated[list[str], NoDecode] = Field(
        default_factory=lambda: [
            "http://100.91.58.36:3000",
            "http://100.91.58.36:8080",
            "http://100.91.58.36:8081",
            "http://100.91.58.36:5173",
            "http://localhost:3000",
            "http://localhost:8080",
            "http://localhost:8081",
            "http://localhost:5173",
            "http://127.0.0.1:8080",
            "http://10.0.2.2:8000",
        ]
    )
    max_request_bytes: int = Field(default=15 * 1024 * 1024, ge=1024)
    max_upload_bytes: int = Field(default=10 * 1024 * 1024, ge=1024)

    database_url: str = "postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub"
    test_database_url: str = (
        "postgresql+asyncpg://sjb:sjb_dev_password@postgres:5432/sjb_venue_hub_test"
    )
    redis_url: str = "redis://redis:6379/0"

    # Adapters
    auth_mode: AuthMode = AuthMode.DEV
    firebase_project_id: str = ""
    firebase_credentials_json: str = ""
    google_oauth_client_id: str = ""
    google_oauth_client_ids: Annotated[list[str], NoDecode] = Field(default_factory=list)

    payment_provider: PaymentProviderType = PaymentProviderType.MOCK
    razorpay_key_id: str = "rzp_test_local_mock"
    razorpay_key_secret: str = "rzp_secret_local_mock"
    razorpay_webhook_secret: str = "rzp_webhook_local_mock"
    razorpay_demo_verify_fallback: bool = False

    sms_provider: SMSProviderType = SMSProviderType.CONSOLE
    sms_provider_api_key: str = ""
    sms_dlt_entity_id: str = ""
    sms_webhook_url: str = ""
    sms_webhook_sim_slot: int = 0
    sms_rate_limit_seconds: float = 3.0
    sms_max_chars: int = 160
    sms_daily_cap: int = 90
    hod_phone_cse: str = ""
    hod_phone_auditorium: str = ""
    hod_phone_gallery: str = ""
    hod_phone_dept_seminar: str = ""
    hod_phone_stadium: str = ""
    hod_phone_board_room: str = ""
    principal_phone: str = ""
    admin_office_phone: str = ""
    hod_phones_json: str = "{}"

    email_provider: EmailProviderType = EmailProviderType.SMTP
    smtp_host: str = "mailpit"
    smtp_port: int = 1025
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_use_tls: bool = False
    smtp_from_email: str = "noreply@sjbit.local"
    smtp_from_name: str = "SJB Venue Hub"
    email_provider_api_key: str = ""

    storage_provider: StorageProviderType = StorageProviderType.MINIO
    s3_endpoint: str = "http://minio:9000"
    s3_public_endpoint: str = "http://100.91.58.36:9000"
    s3_bucket: str = "public-media"
    s3_private_bucket: str = "private-docs"
    s3_region: str = "ap-south-1"
    s3_access_key: str = "minioadmin"
    s3_secret_key: str = "minioadmin"
    cdn_base_url: str = "http://100.91.58.36:9000/public-media"

    push_provider: str = "log"

    llm_provider: LLMProviderType = LLMProviderType.NONE
    llm_api_key: str = ""
    llm_model: str = ""
    llm_base_url: str = ""
    llm_monthly_budget: int = 500_000

    sentry_dsn: str = ""
    log_level: str = "INFO"

    @field_validator("allowed_origins", "google_oauth_client_ids", mode="before")
    @classmethod
    def parse_allowed_origins(cls, v: Any) -> list[str]:
        return _parse_csv_or_json_list(v)

    @property
    def effective_google_client_ids(self) -> list[str]:
        """Deduplicated non-placeholder Google OAuth Client IDs (Web/Android/iOS)."""
        seen: set[str] = set()
        ids: list[str] = []
        for raw in (self.google_oauth_client_id, *self.google_oauth_client_ids):
            cleaned = raw.strip()
            if not cleaned or _is_placeholder_secret(cleaned) or cleaned in seen:
                continue
            seen.add(cleaned)
            ids.append(cleaned)
        return ids

    @model_validator(mode="after")
    def validate_production_constraints(self) -> "Settings":
        if self.app_env == AppEnv.PRODUCTION:
            if self.debug:
                raise ValueError("DEBUG must be false in production.")
            if len(self.secret_key) < 32 or self.secret_key == DEFAULT_DEV_SECRET:
                raise ValueError("SECRET_KEY must be a strong 32+ char secret in production.")
            if self.auth_mode == AuthMode.DEV:
                raise ValueError("AUTH_MODE=dev is forbidden in production.")
            if self.payment_provider == PaymentProviderType.MOCK:
                raise ValueError("PAYMENT_PROVIDER=mock is forbidden in production.")
            if self.sms_provider == SMSProviderType.CONSOLE:
                raise ValueError("SMS_PROVIDER=console is forbidden in production.")
            if self.sms_provider in {SMSProviderType.WEBHOOK, SMSProviderType.TERMUX}:
                if not self.sms_webhook_url.strip():
                    raise ValueError(
                        "SMS_WEBHOOK_URL must be set when SMS_PROVIDER is webhook or termux in production."
                    )
                if not self.sms_provider_api_key.strip():
                    raise ValueError(
                        "SMS_PROVIDER_API_KEY must be set when SMS_PROVIDER is webhook or termux in production."
                    )
            if self.sms_provider == SMSProviderType.WS_RELAY and not self.sms_provider_api_key.strip():
                raise ValueError(
                    "SMS_PROVIDER_API_KEY must be set when SMS_PROVIDER is ws_relay in production."
                )
            if self.storage_provider == StorageProviderType.MINIO:
                raise ValueError("STORAGE_PROVIDER=minio is forbidden in production.")
            if self.push_provider == "log":
                raise ValueError("PUSH_PROVIDER=log is forbidden in production.")
            if self.email_provider == EmailProviderType.SMTP and self.smtp_host == "mailpit":
                raise ValueError("Mailpit SMTP is forbidden in production.")

        if self.razorpay_demo_verify_fallback and (
            self.app_env == AppEnv.PRODUCTION or self.razorpay_mode == "live"
        ):
            raise ValueError(
                "RAZORPAY_DEMO_VERIFY_FALLBACK=true is forbidden when APP_ENV=production "
                "or when using live Razorpay keys (rzp_live_*)."
            )

        if self.payment_provider == PaymentProviderType.RAZORPAY:
            using_all_legacy_mock_defaults = (
                self.razorpay_key_id == "rzp_test_local_mock"
                and self.razorpay_key_secret == "rzp_secret_local_mock"
                and self.razorpay_webhook_secret == "rzp_webhook_local_mock"
            )
            if not using_all_legacy_mock_defaults:
                validate_razorpay_config(self)
            elif self.app_env != AppEnv.PRODUCTION and self.razorpay_demo_verify_fallback:
                _config_logger.warning(
                    "RAZORPAY_DEMO_VERIFY_FALLBACK=true is enabled in non-production mode."
                )
        return self

    @property
    def razorpay_mode(self) -> str:
        """Derived payment mode: 'mock', 'test', or 'live' (or 'invalid')."""
        if self.payment_provider == PaymentProviderType.MOCK:
            return "mock"
        match = _RAZORPAY_KEY_ID_RE.match(self.razorpay_key_id.strip())
        if match:
            return match.group(1)
        return "invalid"

    @property
    def masked_razorpay_key_id(self) -> str:
        """Return masked Razorpay key ID for safe logs and preflight output."""
        if self.payment_provider == PaymentProviderType.MOCK:
            return "MOCK"
        return mask_razorpay_key_id(self.razorpay_key_id)

    @property
    def effective_demo_verify_fallback(self) -> bool:
        """True only when fallback is enabled in non-production test mode."""
        return (
            self.razorpay_demo_verify_fallback
            and self.app_env != AppEnv.PRODUCTION
            and self.payment_provider == PaymentProviderType.RAZORPAY
            and self.razorpay_mode == "test"
        )

    def payment_summary_line(self) -> str:
        """Non-secret startup summary for payments configuration."""
        webhook_state = (
            "MOCK"
            if self.payment_provider == PaymentProviderType.MOCK
            else ("UNSET" if _is_placeholder_secret(self.razorpay_webhook_secret) else "SET")
        )
        return (
            f"payments: provider={self.payment_provider.value} "
            f"mode={self.razorpay_mode.upper()} "
            f"key={self.masked_razorpay_key_id} "
            f"webhook_secret={webhook_state} "
            f"env={self.app_env.value}"
        )


def validate_razorpay_config(settings: Settings) -> str:
    """Validate Razorpay settings fail-closed at startup without echoing secret values.

    Returns derived mode ('mock', 'test', or 'live').
    """
    if settings.razorpay_demo_verify_fallback and (
        settings.app_env == AppEnv.PRODUCTION or settings.razorpay_mode == "live"
    ):
        raise ValueError(
            "RAZORPAY_DEMO_VERIFY_FALLBACK=true is forbidden when APP_ENV=production "
            "or with live Razorpay keys (rzp_live_*)."
        )

    if settings.payment_provider == PaymentProviderType.MOCK:
        if settings.razorpay_demo_verify_fallback:
            _config_logger.warning(
                "STARTUP WARNING: RAZORPAY_DEMO_VERIFY_FALLBACK=true is enabled (inactive in mock mode)."
            )
        return "mock"

    key_id = settings.razorpay_key_id.strip()
    key_secret = settings.razorpay_key_secret.strip()
    webhook_secret = settings.razorpay_webhook_secret.strip()

    if _is_placeholder_secret(key_id):
        raise ValueError(
            "RAZORPAY_KEY_ID must be set to a non-placeholder key when PAYMENT_PROVIDER=razorpay."
        )
    match = _RAZORPAY_KEY_ID_RE.match(key_id)
    if match is None:
        raise ValueError(
            "RAZORPAY_KEY_ID must match ^rzp_(test|live)_[A-Za-z0-9]+$ when PAYMENT_PROVIDER=razorpay."
        )
    mode = match.group(1)

    if _is_placeholder_secret(key_secret):
        raise ValueError(
            "RAZORPAY_KEY_SECRET must be set to a non-placeholder secret when PAYMENT_PROVIDER=razorpay."
        )
    if _is_placeholder_secret(webhook_secret):
        raise ValueError(
            "RAZORPAY_WEBHOOK_SECRET must be set to a non-placeholder secret when PAYMENT_PROVIDER=razorpay."
        )
    if len(webhook_secret) < _MIN_WEBHOOK_SECRET_LEN:
        raise ValueError(
            f"RAZORPAY_WEBHOOK_SECRET must be at least {_MIN_WEBHOOK_SECRET_LEN} characters long."
        )
    if webhook_secret == key_secret:
        raise ValueError(
            "RAZORPAY_WEBHOOK_SECRET must differ from RAZORPAY_KEY_SECRET."
        )

    if settings.app_env in (AppEnv.LOCAL, AppEnv.STAGING) and mode == "live":
        raise ValueError(
            "RAZORPAY_KEY_ID with rzp_live_ prefix is forbidden when APP_ENV is local or staging."
        )
    if settings.app_env == AppEnv.PRODUCTION and mode == "test":
        _config_logger.warning(
            "STARTUP WARNING: PAYMENT_PROVIDER=razorpay is running with TEST keys (rzp_test_*) "
            "while APP_ENV=production. Ensure this is an intentional public demo deployment."
        )
    if settings.razorpay_demo_verify_fallback:
        _config_logger.warning(
            "STARTUP WARNING: RAZORPAY_DEMO_VERIFY_FALLBACK=true is enabled (dev/staging only)."
        )
    return mode


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached application settings and validate runtime payment config."""
    settings = Settings()
    validate_razorpay_config(settings)
    _config_logger.info(settings.payment_summary_line())
    return settings
