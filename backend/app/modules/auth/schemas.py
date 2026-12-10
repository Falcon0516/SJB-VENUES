"""Pydantic schemas for renter and staff authentication."""

import uuid
from datetime import datetime
from typing import Annotated, Literal

from email_validator import EmailNotValidError, validate_email
from pydantic import AfterValidator, BaseModel, ConfigDict, Field, WithJsonSchema

from app.core.enums import RenterType


def _validate_app_email(value: str) -> str:
    clean = value.strip()
    if not clean:
        raise ValueError("Email address must not be empty.")
    try:
        if clean.lower().endswith(".local"):
            # Preserve full RFC syntax/local-part checks while permitting dev .local seed domains
            probe = f"{clean[:-6]}.test"
            validate_email(probe, check_deliverability=False, test_environment=True)
            return clean.lower()
        info = validate_email(clean, check_deliverability=False, test_environment=True)
        return info.normalized.lower()
    except EmailNotValidError as exc:
        raise ValueError(str(exc)) from exc


AppEmailStr = Annotated[
    str,
    AfterValidator(_validate_app_email),
    WithJsonSchema({"type": "string", "format": "email"}),
]


class DevFirebaseTokenRequest(BaseModel):
    provider: Literal["google", "phone"]
    identifier: str = Field(min_length=3, max_length=255)


class DevFirebaseTokenResponse(BaseModel):
    id_token: str


class FirebaseAuthRequest(BaseModel):
    id_token: str = Field(min_length=5)
    renter_type: RenterType | None = None
    name: str | None = Field(default=None, min_length=1, max_length=200)


class EmailOtpRequest(BaseModel):
    email: AppEmailStr


class EmailOtpVerifyRequest(BaseModel):
    email: AppEmailStr
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")
    name: str | None = Field(default=None, min_length=1, max_length=200)
    renter_type: RenterType = RenterType.EXTERNAL_INDIVIDUAL


class PhoneOtpRequest(BaseModel):
    phone: str = Field(min_length=8, max_length=20, pattern=r"^\+?[0-9]{8,15}$")


class PhoneOtpVerifyRequest(BaseModel):
    phone: str = Field(min_length=8, max_length=20, pattern=r"^\+?[0-9]{8,15}$")
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")
    name: str | None = Field(default=None, min_length=1, max_length=200)
    renter_type: RenterType = RenterType.EXTERNAL_INDIVIDUAL


class PasswordSetRequest(BaseModel):
    new_password: str = Field(min_length=8, max_length=128)


class RenterLoginRequest(BaseModel):
    identifier: str = Field(min_length=3, max_length=320)
    password: str = Field(min_length=1, max_length=128)


class RefreshTokenRequest(BaseModel):
    refresh_token: str = Field(min_length=16)


class LogoutRequest(BaseModel):
    refresh_token: str | None = None
    revoke_all: bool = False


class AuthUserSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    email: str | None
    phone: str | None
    role_type: str
    renter_type: str | None
    is_verified: bool
    locale: str


class TokenSessionResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_at: datetime
    user: AuthUserSummary
    needs_password_setup: bool = False


class StaffLoginRequest(BaseModel):
    email: AppEmailStr
    password: str = Field(min_length=1, max_length=128)


class StaffLoginChallengeResponse(BaseModel):
    two_factor_required: bool = True
    temp_token: str
    totp_enrolled: bool
    methods: list[str]


class StaffTwoFactorEmailRequest(BaseModel):
    temp_token: str = Field(min_length=10)


class StaffTwoFactorVerifyRequest(BaseModel):
    temp_token: str = Field(min_length=10)
    code: str = Field(min_length=4, max_length=32)


class TotpEnrollResponse(BaseModel):
    secret: str
    provisioning_uri: str
    qr_data_uri: str


class TotpConfirmRequest(BaseModel):
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")


class TotpConfirmResponse(BaseModel):
    enabled: bool = True
    recovery_codes: list[str]


class StaffPasswordResetRequest(BaseModel):
    email: AppEmailStr


class StaffPasswordResetConfirmRequest(BaseModel):
    email: AppEmailStr
    code: str = Field(min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(min_length=8, max_length=128)


class MessageResponse(BaseModel):
    message: str
