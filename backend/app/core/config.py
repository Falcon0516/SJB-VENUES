"""Application settings loaded from environment variables."""

import json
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

    payment_provider: PaymentProviderType = PaymentProviderType.MOCK
    razorpay_key_id: str = "rzp_test_local_mock"
    razorpay_key_secret: str = "rzp_secret_local_mock"
    razorpay_webhook_secret: str = "rzp_webhook_local_mock"

    sms_provider: SMSProviderType = SMSProviderType.CONSOLE
    sms_provider_api_key: str = ""
    sms_dlt_entity_id: str = ""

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
    llm_monthly_budget: int = 500_000

    sentry_dsn: str = ""
    log_level: str = "INFO"

    @field_validator("allowed_origins", mode="before")
    @classmethod
    def parse_allowed_origins(cls, v: Any) -> list[str]:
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
            if self.storage_provider == StorageProviderType.MINIO:
                raise ValueError("STORAGE_PROVIDER=minio is forbidden in production.")
            if self.push_provider == "log":
                raise ValueError("PUSH_PROVIDER=log is forbidden in production.")
            if self.email_provider == EmailProviderType.SMTP and self.smtp_host == "mailpit":
                raise ValueError("Mailpit SMTP is forbidden in production.")
        return self


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    """Return cached application settings."""
    return Settings()
