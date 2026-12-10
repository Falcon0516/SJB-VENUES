"""Authentication FastAPI routers for renters, staff 2FA, and admin session revocation."""

import uuid

from fastapi import APIRouter, Depends, Request
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.models.auth import User
from app.core.redis import get_redis
from app.modules.auth import service
from app.modules.auth.deps import get_current_user, get_optional_user
from app.modules.auth.schemas import (
    DevFirebaseTokenRequest,
    DevFirebaseTokenResponse,
    EmailOtpRequest,
    EmailOtpVerifyRequest,
    FirebaseAuthRequest,
    LogoutRequest,
    MessageResponse,
    PasswordSetRequest,
    PhoneOtpRequest,
    PhoneOtpVerifyRequest,
    RefreshTokenRequest,
    RenterLoginRequest,
    StaffLoginChallengeResponse,
    StaffLoginRequest,
    StaffPasswordResetConfirmRequest,
    StaffPasswordResetRequest,
    StaffTwoFactorEmailRequest,
    StaffTwoFactorVerifyRequest,
    TokenSessionResponse,
    TotpConfirmRequest,
    TotpConfirmResponse,
    TotpEnrollResponse,
)
from app.modules.rbac.deps import StaffContext, require_permission

router = APIRouter(prefix="/auth", tags=["Renter Auth"])
staff_auth_router = APIRouter(prefix="/staff/auth", tags=["Staff Auth"])
admin_auth_router = APIRouter(prefix="/admin/users", tags=["Admin Users"])


@router.post("/dev/firebase-token", response_model=DevFirebaseTokenResponse)
async def create_dev_firebase_token(
    payload: DevFirebaseTokenRequest,
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> DevFirebaseTokenResponse:
    """Dev-only helper producing signed `dev:<provider>:<identifier>:<sig>` tokens."""
    token = await service.issue_dev_firebase_token(
        settings, adapters, provider=payload.provider, identifier=payload.identifier
    )
    return DevFirebaseTokenResponse(id_token=token)


@router.post("/firebase", response_model=TokenSessionResponse)
async def firebase_auth_exchange(
    payload: FirebaseAuthRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> TokenSessionResponse:
    """Exchange Firebase (or signed dev) ID token for an app session."""
    return await service.exchange_firebase_token(
        db,
        settings,
        adapters,
        id_token=payload.id_token,
        renter_type=payload.renter_type,
        name=payload.name,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
    )


@router.post("/email/request-otp", response_model=MessageResponse)
async def request_email_otp(
    payload: EmailOtpRequest,
    request: Request,
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> MessageResponse:
    await service.request_email_otp(
        redis,
        adapters,
        email=str(payload.email),
        client_ip=getattr(request.state, "client_ip", None),
    )
    return MessageResponse(message="Verification code sent to your email address.")


@router.post("/email/verify-otp", response_model=TokenSessionResponse)
async def verify_email_otp(
    payload: EmailOtpVerifyRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> TokenSessionResponse:
    return await service.verify_email_otp(
        db,
        redis,
        settings,
        email=str(payload.email),
        code=payload.code,
        name=payload.name,
        renter_type=payload.renter_type,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
    )


@router.post("/phone/request-otp", response_model=MessageResponse)
async def request_phone_otp(
    payload: PhoneOtpRequest,
    request: Request,
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> MessageResponse:
    await service.request_phone_otp(
        redis,
        adapters,
        phone=payload.phone,
        client_ip=getattr(request.state, "client_ip", None),
    )
    return MessageResponse(message="Verification code sent via SMS.")


@router.post("/phone/verify-otp", response_model=TokenSessionResponse)
async def verify_phone_otp(
    payload: PhoneOtpVerifyRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> TokenSessionResponse:
    return await service.verify_phone_otp(
        db,
        redis,
        settings,
        phone=payload.phone,
        code=payload.code,
        name=payload.name,
        renter_type=payload.renter_type,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
    )


@router.post("/password/set", response_model=MessageResponse)
async def set_password(
    payload: PasswordSetRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> MessageResponse:
    await service.set_password(db, user=user, new_password=payload.new_password)
    return MessageResponse(message="Password updated successfully.")


@router.post("/login", response_model=TokenSessionResponse)
async def login_renter(
    payload: RenterLoginRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> TokenSessionResponse:
    return await service.login_renter_password(
        db,
        redis,
        settings,
        identifier=payload.identifier,
        password=payload.password,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
    )


@router.post("/refresh", response_model=TokenSessionResponse)
async def refresh_tokens(
    payload: RefreshTokenRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenSessionResponse:
    return await service.refresh_session(
        db,
        settings,
        raw_refresh_token=payload.refresh_token,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post("/logout", response_model=MessageResponse)
async def logout(
    payload: LogoutRequest,
    user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> MessageResponse:
    await service.logout(
        db,
        redis,
        settings,
        user=user,
        raw_refresh_token=payload.refresh_token,
        revoke_all=payload.revoke_all,
    )
    return MessageResponse(message="Signed out successfully.")


@staff_auth_router.post("/login", response_model=StaffLoginChallengeResponse)
async def staff_login(
    payload: StaffLoginRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> StaffLoginChallengeResponse:
    return await service.staff_login(
        db,
        redis,
        email=str(payload.email),
        password=payload.password,
        client_ip=getattr(request.state, "client_ip", None),
    )


@staff_auth_router.post("/2fa/request-email-code", response_model=MessageResponse)
async def staff_2fa_email_code(
    payload: StaffTwoFactorEmailRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> MessageResponse:
    await service.request_staff_2fa_email_code(
        db,
        redis,
        adapters,
        temp_token=payload.temp_token,
        client_ip=getattr(request.state, "client_ip", None),
    )
    return MessageResponse(message="A 2FA verification code has been sent to your email.")


@staff_auth_router.post("/2fa/verify", response_model=TokenSessionResponse)
async def staff_2fa_verify(
    payload: StaffTwoFactorVerifyRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> TokenSessionResponse:
    return await service.verify_staff_2fa(
        db,
        redis,
        settings,
        temp_token=payload.temp_token,
        code=payload.code,
        user_agent=request.headers.get("User-Agent"),
        client_ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_auth_router.post("/totp/enroll", response_model=TotpEnrollResponse)
async def staff_totp_enroll(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TotpEnrollResponse:
    return await service.enroll_staff_totp(db, user=user)


@staff_auth_router.post("/totp/confirm", response_model=TotpConfirmResponse)
async def staff_totp_confirm(
    payload: TotpConfirmRequest,
    request: Request,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> TotpConfirmResponse:
    return await service.confirm_staff_totp(
        db,
        user=user,
        code=payload.code,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_auth_router.post("/password-reset/request", response_model=MessageResponse)
async def staff_password_reset_request(
    payload: StaffPasswordResetRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> MessageResponse:
    await service.request_staff_password_reset(
        db,
        redis,
        adapters,
        email=str(payload.email),
        client_ip=getattr(request.state, "client_ip", None),
    )
    return MessageResponse(
        message="If that staff email is registered, a password reset code has been sent."
    )


@staff_auth_router.post("/password-reset/confirm", response_model=MessageResponse)
async def staff_password_reset_confirm(
    payload: StaffPasswordResetConfirmRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> MessageResponse:
    await service.confirm_staff_password_reset(
        db,
        redis,
        email=str(payload.email),
        code=payload.code,
        new_password=payload.new_password,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return MessageResponse(message="Staff password has been reset. Please sign in again.")


@admin_auth_router.post("/{user_id}/revoke-sessions", response_model=MessageResponse)
async def revoke_user_sessions(
    user_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.USERS_MANAGE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> MessageResponse:
    count = await service.revoke_user_sessions(
        db,
        redis,
        actor=staff.user,
        target_user_id=user_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return MessageResponse(message=f"Revoked {count} active refresh token(s) and active sessions.")
