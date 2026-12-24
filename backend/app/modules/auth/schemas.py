"""Pydantic schemas for renter and staff authentication."""

import re
import uuid
from datetime import datetime
from typing import Annotated, Any, Literal

from email_validator import EmailNotValidError, validate_email
from pydantic import (
    AfterValidator,
    BaseModel,
    ConfigDict,
    Field,
    WithJsonSchema,
    field_validator,
    model_validator,
)

from app.core.enums import RenterType
from app.modules.invoices.tax import validate_gstin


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


class GoogleAuthConfigResponse(BaseModel):
    enabled: bool
    client_id: str | None = None


class GoogleAuthRequest(BaseModel):
    id_token: str | None = Field(default=None, min_length=10)
    access_token: str | None = Field(default=None, min_length=10)
    renter_type: RenterType | None = None
    name: str | None = Field(default=None, min_length=1, max_length=200)

    @model_validator(mode="after")
    def require_at_least_one_token(self) -> "GoogleAuthRequest":
        if not (self.id_token and self.id_token.strip()) and not (
            self.access_token and self.access_token.strip()
        ):
            raise ValueError("Either id_token or access_token must be provided.")
        return self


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

    @model_validator(mode="before")
    @classmethod
    def accept_password_alias(cls, data: Any) -> Any:
        if isinstance(data, dict) and "new_password" not in data and "password" in data:
            return {**data, "new_password": data["password"]}
        return data


class RenterLoginRequest(BaseModel):
    identifier: str = Field(min_length=3, max_length=320)
    password: str = Field(min_length=1, max_length=128)


class RefreshTokenRequest(BaseModel):
    refresh_token: str = Field(min_length=16)
    app_scope: Literal["renter", "staff"] | None = None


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


_PHONE_RE = re.compile(r"^\+?[0-9]{8,15}$")
MeMediaPurpose = Literal["profile_photo", "institution_banner"]


class ProfileRead(BaseModel):
    id: uuid.UUID
    email: str | None = None
    full_name: str
    phone: str | None = None
    role_type: str
    renter_type: str | None = None
    is_verified: bool
    photo_url: str | None = None
    banner_url: str | None = None
    profession: str | None = None
    organisation: str | None = None
    org_description: str | None = None
    gstin: str | None = None
    billing_state_code: str | None = None
    billing_state_name: str | None = None
    billing_address: str | None = None
    extra: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime
    updated_at: datetime


class ProfileUpdateRequest(BaseModel):
    full_name: str | None = Field(default=None, min_length=1, max_length=200)
    phone: str | None = Field(default=None, max_length=20)
    renter_type: RenterType | None = None
    photo_url: str | None = Field(default=None, max_length=1000)
    banner_url: str | None = Field(default=None, max_length=1000)
    profession: str | None = Field(default=None, max_length=200)
    organisation: str | None = Field(default=None, max_length=255)
    org_description: str | None = Field(default=None, max_length=4000)
    gstin: str | None = Field(default=None, max_length=15)
    billing_state_code: str | None = Field(default=None, max_length=10)
    billing_state_name: str | None = Field(default=None, max_length=100)
    billing_address: str | None = Field(default=None, max_length=2000)
    extra: dict[str, Any] | None = None

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: str | None) -> str | None:
        if v is None:
            return None
        clean = v.strip()
        if not clean:
            return None
        if not _PHONE_RE.match(clean):
            raise ValueError("Phone number must contain 8-15 digits with optional leading '+'.")
        return clean

    @field_validator("gstin")
    @classmethod
    def check_gstin(cls, v: str | None) -> str | None:
        return validate_gstin(v)


class MeMediaPresignRequest(BaseModel):
    filename: str = Field(min_length=1, max_length=255)
    mime: str = Field(min_length=3, max_length=120)
    size_bytes: int = Field(gt=0)
    purpose: MeMediaPurpose = "profile_photo"


class MeMediaCompleteRequest(BaseModel):
    storage_key: str = Field(min_length=1, max_length=500)
    purpose: MeMediaPurpose = "profile_photo"
    alt_text: str | None = Field(default=None, max_length=300)


class MeMediaCompleteResponse(BaseModel):
    url: str
    purpose: MeMediaPurpose
    url_variants: dict[str, Any] = Field(default_factory=dict)


SmsRoutingRoleLiteral = Literal["principal", "management", "hod"]


class AdminUserDocumentRead(BaseModel):
    id: uuid.UUID
    kind: str
    file_name: str
    status: str


class AdminUserRead(BaseModel):
    id: uuid.UUID
    name: str
    email: str | None = None
    phone: str | None = None
    role_type: str
    is_verified: bool
    is_blocked: bool
    block_reason: str | None = None
    organisation_name: str | None = None
    designation: str | None = None
    department_code: str | None = None
    staff_role: str | None = None
    sms_routing_roles: list[str] = Field(default_factory=list)
    assigned_venue_ids: list[uuid.UUID] = Field(default_factory=list)
    documents: list[AdminUserDocumentRead] = Field(default_factory=list)
    bookings_count: int = 0
    totp_enabled: bool = False
    created_at: datetime
    updated_at: datetime


class AdminUserListResponse(BaseModel):
    items: list[AdminUserRead]


class AdminStaffCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    designation: str | None = Field(default=None, max_length=160)
    email: AppEmailStr | None = None
    phone: str | None = Field(default=None, max_length=32)
    department_code: str | None = Field(default=None, max_length=40)
    staff_role: str = Field(default="venue_coordinator", max_length=64)
    sms_routing_roles: list[SmsRoutingRoleLiteral] = Field(default_factory=list, max_length=5)
    assigned_venue_ids: list[uuid.UUID] = Field(default_factory=list, max_length=50)
    password: str | None = Field(default=None, min_length=8, max_length=128)


class AdminUserUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    designation: str | None = Field(default=None, max_length=160)
    email: AppEmailStr | None = None
    phone: str | None = Field(default=None, max_length=32)
    department_code: str | None = Field(default=None, max_length=40)
    staff_role: str | None = Field(default=None, max_length=64)
    sms_routing_roles: list[SmsRoutingRoleLiteral] | None = Field(default=None, max_length=5)
    assigned_venue_ids: list[uuid.UUID] | None = Field(default=None, max_length=50)
    is_verified: bool | None = None
    is_blocked: bool | None = None
    block_reason: str | None = Field(default=None, max_length=500)

