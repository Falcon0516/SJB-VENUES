"""Authentication business logic: OTPs, Firebase/dev exchange, Argon2id, rotating refresh tokens, and staff 2FA."""

import json
import uuid
from collections.abc import Awaitable
from datetime import timedelta
from typing import Any, Literal, cast

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.auth_provider import (
    DevAuthProvider,
    GoogleOAuthVerifier,
    VerifiedExternalIdentity,
    get_google_oauth_verifier,
)
from app.adapters.registry import AdapterRegistry
from app.core.config import Settings, get_settings
from app.core.database import new_uuid7
from app.core.enums import (
    AppEnv,
    AuthMode,
    AuthProvider,
    ErrorCode,
    NotificationChannel,
    NotificationDeliveryStatus,
    RenterType,
    SMSProviderType,
    UserRoleType,
)
from app.core.errors import AppError
from app.core.models.auth import Profile, StaffTotp, User
from app.core.models.content import NotificationLog
from app.core.rate_limit import consume_rate_limit
from app.core.security import (
    build_totp_provisioning_uri,
    create_access_token,
    create_temp_2fa_token,
    decode_jwt,
    decrypt_secret,
    encrypt_secret,
    generate_otp_code,
    generate_qr_data_uri,
    generate_recovery_codes,
    generate_refresh_token,
    generate_totp_secret,
    hash_otp,
    hash_password,
    hash_token,
    validate_password_strength,
    verify_otp_hash,
    verify_password,
    verify_totp_code,
)
from app.core.time import utc_now
from app.modules.audit import service as audit_service
from app.modules.auth import repository
from app.modules.auth.deps import user_revoked_after_key
from app.modules.auth.schemas import (
    AdminStaffCreateRequest,
    AdminUserDocumentRead,
    AdminUserListResponse,
    AdminUserRead,
    AdminUserUpdateRequest,
    AuthUserSummary,
    MeMediaCompleteRequest,
    MeMediaCompleteResponse,
    MeMediaPresignRequest,
    MeMediaPurpose,
    ProfileRead,
    ProfileUpdateRequest,
    StaffLoginChallengeResponse,
    TokenSessionResponse,
    TotpConfirmResponse,
    TotpEnrollResponse,
)
from app.modules.invoices.tax import INDIAN_STATE_CODES
from app.modules.media.processor import ALLOWED_IMAGE_MIMES, process_image_to_storage
from app.modules.media.schemas import MediaPresignResponse
from app.modules.notifications.hod_resolver import normalize_e164_phone
from app.workers.jobs.sms_queue import (
    SMS_LAST_SENT_AT_KEY,
    SMS_OTP_RESULT_PREFIX,
    enqueue_sms_delivery,
    sms_daily_count_key,
)

OTP_TTL_SECONDS = 5 * 60
OTP_RESEND_COOLDOWN_SECONDS = 30
OTP_MAX_ATTEMPTS = 5
STAFF_MAX_FAILED_LOGINS = 5
STAFF_LOCKOUT_MINUTES = 15

# Seeded demo renter phones where '123456' always works in APP_ENV=local & AUTH_MODE=dev
SEEDED_DEMO_PHONES: frozenset[str] = frozenset(
    {
        "+919900000001",
        "+919900000002",
        "+919900000003",
        "+919900000004",
        "+919900000005",
    }
)


def _ensure_not_blocked(user: User) -> None:
    if user.is_blocked:
        raise AppError(
            ErrorCode.ACCOUNT_BLOCKED,
            "Your account has been blocked. Contact college administration.",
            status_code=status.HTTP_403_FORBIDDEN,
        )


def _ensure_renter_account(user: User) -> None:
    if user.role_type != UserRoleType.RENTER.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Staff accounts must sign in through the staff portal.",
            status_code=status.HTTP_403_FORBIDDEN,
        )


async def _mark_sessions_revoked(redis: Redis, user_id: uuid.UUID, ttl_min: int | None = None) -> None:
    access_ttl_min = ttl_min if ttl_min is not None else get_settings().jwt_access_ttl_min
    await redis.set(
        user_revoked_after_key(user_id),
        str(int(utc_now().timestamp() * 1_000_000)),
        ex=max(3600, access_ttl_min * 60),
    )


def _add_auth_provider(user: User, provider: AuthProvider) -> None:
    providers = list(user.auth_providers or [])
    if provider.value not in providers:
        providers.append(provider.value)
        user.auth_providers = providers


async def _issue_session(
    db: AsyncSession,
    settings: Settings,
    user: User,
    *,
    family_id: uuid.UUID | None = None,
    user_agent: str | None = None,
    ip_address: str | None = None,
) -> TokenSessionResponse:
    fam_id = family_id or new_uuid7()
    raw_refresh = generate_refresh_token()
    refresh_exp = utc_now() + timedelta(days=settings.jwt_refresh_ttl_days)
    await repository.create_refresh_token_row(
        db,
        user_id=user.id,
        family_id=fam_id,
        token_hash=hash_token(raw_refresh),
        expires_at=refresh_exp,
        user_agent=user_agent,
        ip_address=ip_address,
    )
    access_token, access_exp = create_access_token(
        user.id,
        user.role_type,
        session_family_id=fam_id,
    )
    return TokenSessionResponse(
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_at=access_exp,
        user=AuthUserSummary.model_validate(user),
        needs_password_setup=user.password_hash is None,
    )


def _otp_key(channel: str, subject: str) -> str:
    return f"auth:otp:{channel}:{subject}"


def _otp_cooldown_key(channel: str, subject: str) -> str:
    return f"auth:otp_cd:{channel}:{subject}"


async def _store_and_limit_otp(
    redis: Redis,
    *,
    channel: str,
    subject: str,
    client_ip: str | None,
) -> str:
    await consume_rate_limit(
        redis,
        bucket_key=f"otp_req:{channel}:subj:{subject}",
        capacity=5,
        refill_per_second=5 / 300.0,
    )
    if client_ip:
        await consume_rate_limit(
            redis,
            bucket_key=f"otp_req:{channel}:ip:{client_ip}",
            capacity=15,
            refill_per_second=15 / 300.0,
        )

    cd_key = _otp_cooldown_key(channel, subject)
    cd_ttl = await redis.ttl(cd_key)
    if cd_ttl and cd_ttl > 0:
        raise AppError(
            ErrorCode.RATE_LIMITED,
            f"Please wait {cd_ttl} seconds before requesting another OTP.",
            details={"retry_after_seconds": cd_ttl},
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            headers={"Retry-After": str(cd_ttl)},
        )

    code = generate_otp_code(6)
    otp_payload = json.dumps({"hash": hash_otp(code, f"{channel}:{subject}"), "attempts": 0})
    await redis.set(_otp_key(channel, subject), otp_payload, ex=OTP_TTL_SECONDS)
    await redis.set(cd_key, "1", ex=OTP_RESEND_COOLDOWN_SECONDS)
    return code


async def _verify_stored_otp(
    redis: Redis,
    *,
    channel: str,
    subject: str,
    code: str,
) -> None:
    key = _otp_key(channel, subject)
    raw = await redis.get(key)
    if raw is None:
        raise AppError(
            ErrorCode.OTP_EXPIRED,
            "Verification code has expired or was not requested.",
            status_code=status.HTTP_400_BAD_REQUEST,
        )

    data = json.loads(raw)
    attempts = int(data.get("attempts", 0))
    if attempts >= OTP_MAX_ATTEMPTS:
        await redis.delete(key)
        raise AppError(
            ErrorCode.OTP_INVALID,
            "Maximum verification attempts exceeded. Please request a new code.",
            status_code=status.HTTP_400_BAD_REQUEST,
        )

    if not verify_otp_hash(code, f"{channel}:{subject}", str(data["hash"])):
        attempts += 1
        ttl = await redis.ttl(key)
        if attempts >= OTP_MAX_ATTEMPTS:
            await redis.delete(key)
        elif ttl and ttl > 0:
            data["attempts"] = attempts
            await redis.set(key, json.dumps(data), ex=ttl)
        raise AppError(
            ErrorCode.OTP_INVALID,
            "Invalid verification code.",
            details={"attempts_remaining": max(0, OTP_MAX_ATTEMPTS - attempts)},
            status_code=status.HTTP_400_BAD_REQUEST,
        )

    await redis.delete(key)


async def issue_dev_firebase_token(
    settings: Settings, adapters: AdapterRegistry, *, provider: str, identifier: str
) -> str:
    if (
        settings.app_env == AppEnv.PRODUCTION
        or settings.auth_mode != AuthMode.DEV
        or not isinstance(adapters.auth, DevAuthProvider)
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Dev Firebase token endpoint is disabled outside dev auth mode.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    return adapters.auth.sign_dev_token(provider, identifier)


async def _complete_external_identity_login(
    db: AsyncSession,
    settings: Settings,
    *,
    identity: VerifiedExternalIdentity,
    renter_type: RenterType | None,
    name: str | None,
    user_agent: str | None,
    client_ip: str | None,
) -> TokenSessionResponse:
    user = await repository.get_user_by_firebase_uid(db, identity.uid)
    if user is None and identity.email:
        user = await repository.get_user_by_email(db, identity.email)
    if user is None and identity.phone:
        user = await repository.get_user_by_phone(db, identity.phone)

    provider_enum = (
        AuthProvider.FIREBASE_PHONE
        if identity.provider == "phone"
        else AuthProvider.FIREBASE_GOOGLE
    )

    if user is None:
        user = await repository.create_user_with_profile(
            db,
            name=name or identity.name or "Renter",
            email=identity.email,
            phone=identity.phone,
            role_type=UserRoleType.RENTER.value,
            renter_type=(renter_type or RenterType.EXTERNAL_INDIVIDUAL).value,
            auth_providers=[provider_enum.value],
            is_verified=True,
            firebase_uid=identity.uid,
        )
    else:
        _ensure_not_blocked(user)
        _ensure_renter_account(user)
        if user.firebase_uid is None:
            user.firebase_uid = identity.uid
        if identity.email_verified:
            user.is_verified = True
        _add_auth_provider(user, provider_enum)

    session = await _issue_session(
        db, settings, user, user_agent=user_agent, ip_address=client_ip
    )
    await db.commit()
    return session


async def exchange_firebase_token(
    db: AsyncSession,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    id_token: str,
    renter_type: RenterType | None,
    name: str | None,
    user_agent: str | None,
    client_ip: str | None,
) -> TokenSessionResponse:
    identity = await adapters.auth.verify_id_token(id_token)
    return await _complete_external_identity_login(
        db,
        settings,
        identity=identity,
        renter_type=renter_type,
        name=name,
        user_agent=user_agent,
        client_ip=client_ip,
    )


async def exchange_google_oauth_token(
    db: AsyncSession,
    settings: Settings,
    *,
    id_token: str | None,
    access_token: str | None,
    renter_type: RenterType | None,
    name: str | None,
    user_agent: str | None,
    client_ip: str | None,
    verifier: GoogleOAuthVerifier | None = None,
) -> TokenSessionResponse:
    allowed_client_ids = settings.effective_google_client_ids
    if not allowed_client_ids:
        raise AppError(
            ErrorCode.SERVICE_UNAVAILABLE,
            "Google OAuth is not configured on the server.",
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        )
    active_verifier = verifier or get_google_oauth_verifier()
    if id_token and id_token.strip():
        identity = await active_verifier.verify_id_token(
            id_token.strip(), allowed_client_ids
        )
    elif access_token and access_token.strip():
        identity = await active_verifier.verify_access_token(
            access_token.strip(), allowed_client_ids
        )
    else:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Google sign-in token is required.",
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )

    return await _complete_external_identity_login(
        db,
        settings,
        identity=identity,
        renter_type=renter_type,
        name=name,
        user_agent=user_agent,
        client_ip=client_ip,
    )


async def request_email_otp(
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    email: str,
    client_ip: str | None,
) -> None:
    clean_email = email.lower().strip()
    code = await _store_and_limit_otp(
        redis, channel="email", subject=clean_email, client_ip=client_ip
    )
    await adapters.email.send_email(
        to=clean_email,
        subject="Your SJB Venue Hub verification code",
        body_text=(
            f"Your verification code is {code}. It expires in 5 minutes.\n\n"
            "If you did not request this code, you may ignore this email."
        ),
        body_html=(
            f"<p>Your SJB Venue Hub verification code is "
            f"<strong style='font-size:18px;letter-spacing:2px'>{code}</strong>.</p>"
            f"<p>This code expires in 5 minutes.</p>"
        ),
    )


async def verify_email_otp(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    email: str,
    code: str,
    name: str | None,
    renter_type: RenterType,
    user_agent: str | None,
    client_ip: str | None,
) -> TokenSessionResponse:
    clean_email = email.lower().strip()
    await _verify_stored_otp(redis, channel="email", subject=clean_email, code=code)

    user = await repository.get_user_by_email(db, clean_email)
    if user is None:
        display_name = name or clean_email.split("@")[0].replace(".", " ").title()
        user = await repository.create_user_with_profile(
            db,
            name=display_name,
            email=clean_email,
            role_type=UserRoleType.RENTER.value,
            renter_type=renter_type.value,
            auth_providers=[AuthProvider.EMAIL_OTP.value],
            is_verified=True,
        )
    else:
        _ensure_not_blocked(user)
        _ensure_renter_account(user)
        user.is_verified = True
        _add_auth_provider(user, AuthProvider.EMAIL_OTP)

    session = await _issue_session(
        db, settings, user, user_agent=user_agent, ip_address=client_ip
    )
    await db.commit()
    return session


async def request_phone_otp(
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    phone: str,
    client_ip: str | None,
    db: AsyncSession | None = None,
    settings: Settings | None = None,
) -> None:
    import json
    import time

    from app.modules.notifications.sms_gateway_ws import is_ws_gateway_online

    cfg = settings or get_settings()
    clean_phone = normalize_e164_phone(phone) or phone.strip()
    code = await _store_and_limit_otp(
        redis, channel="phone", subject=clean_phone, client_ip=client_ip
    )
    redacted_body = "Your SJB Venue Hub OTP is ******. Valid for 5 minutes."
    log_row: NotificationLog | None = None
    if db is not None:
        log_row = NotificationLog(
            user_id=None,
            booking_id=None,
            event="phone_otp",
            channel=NotificationChannel.SMS.value,
            recipient=clean_phone,
            subject="Phone Login OTP",
            body=redacted_body,
            status=NotificationDeliveryStatus.QUEUED.value,
        )
        db.add(log_row)
        await db.commit()

    if cfg.sms_provider == SMSProviderType.WS_RELAY:
        online, _meta = await is_ws_gateway_online(redis)
        if not online:
            if cfg.app_env == AppEnv.LOCAL and clean_phone in SEEDED_DEMO_PHONES:
                if log_row is not None and db is not None:
                    log_row.status = NotificationDeliveryStatus.SKIPPED.value
                    log_row.error_message = "WS SMS relay offline (seeded demo OTP bypass active)."
                    await db.commit()
                return
            if log_row is not None and db is not None:
                log_row.status = NotificationDeliveryStatus.FAILED.value
                log_row.error_message = "Phone SMS relay is offline."
                await db.commit()
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Phone SMS gateway is offline. Open Termux on the gateway phone and retry.",
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        log_id_str = str(log_row.id) if log_row is not None else uuid.uuid4().hex
        result_key = f"{SMS_OTP_RESULT_PREFIX}{log_id_str}"
        await enqueue_sms_delivery(
            redis,
            log_id=log_id_str,
            phone=clean_phone,
            message=f"Your SJB Venue Hub OTP is {code}. Valid for 5 minutes.",
            recipient_label="Phone Login OTP",
            priority=True,
            attempt=1,
            result_key=result_key,
        )
        popped = await cast(
            Awaitable[list[Any] | None],
            redis.blpop([result_key], timeout=12),
        )
        if not popped:
            if log_row is not None and db is not None:
                log_row.status = NotificationDeliveryStatus.FAILED.value
                log_row.error_message = "Timed out waiting for phone SMS gateway."
                await db.commit()
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Timed out waiting for phone SMS gateway. Please try again.",
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            )
        raw_res = popped[1]
        parsed_res = json.loads(raw_res) if isinstance(raw_res, str) else {}
        if not parsed_res.get("ok"):
            err = str(parsed_res.get("error") or "Phone SMS gateway failed.")
            if log_row is not None and db is not None:
                log_row.status = NotificationDeliveryStatus.FAILED.value
                log_row.error_message = err[:500]
                await db.commit()
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                f"Could not send OTP SMS: {err}",
                status_code=status.HTTP_502_BAD_GATEWAY,
            )
        if log_row is not None and db is not None:
            log_row.status = NotificationDeliveryStatus.SENT.value
            log_row.provider_message_id = str(parsed_res.get("message_id") or "")
            log_row.sent_at = utc_now()
            await db.commit()
        return

    try:
        sms_res = await adapters.sms.send_sms(
            clean_phone,
            f"Your SJB Venue Hub OTP is {code}. Valid for 5 minutes.",
        )
        await redis.set(SMS_LAST_SENT_AT_KEY, str(time.time()), ex=3600)
        daily_key = sms_daily_count_key()
        await redis.incr(daily_key)
        await redis.expire(daily_key, 172_800)
        if log_row is not None and db is not None:
            log_row.status = NotificationDeliveryStatus.SENT.value
            log_row.provider_message_id = sms_res.message_id
            log_row.sent_at = utc_now()
            await db.commit()
    except Exception as exc:
        if log_row is not None and db is not None:
            log_row.status = NotificationDeliveryStatus.FAILED.value
            log_row.error_message = str(exc)[:500]
            await db.commit()
        raise


async def verify_phone_otp(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    phone: str,
    code: str,
    name: str | None,
    renter_type: RenterType,
    user_agent: str | None,
    client_ip: str | None,
) -> TokenSessionResponse:
    clean_phone = normalize_e164_phone(phone) or phone.strip()
    demo_bypass = (
        settings.app_env == AppEnv.LOCAL
        and settings.auth_mode == AuthMode.DEV
        and clean_phone in SEEDED_DEMO_PHONES
        and code == "123456"
    )
    if not demo_bypass:
        await _verify_stored_otp(redis, channel="phone", subject=clean_phone, code=code)
    else:
        await redis.delete(_otp_key("phone", clean_phone))

    user = await repository.get_user_by_phone(db, clean_phone)
    if user is None:
        user = await repository.create_user_with_profile(
            db,
            name=name or "Renter",
            phone=clean_phone,
            role_type=UserRoleType.RENTER.value,
            renter_type=renter_type.value,
            auth_providers=[AuthProvider.PHONE_OTP.value],
            is_verified=True,
        )
    else:
        _ensure_not_blocked(user)
        _ensure_renter_account(user)
        user.is_verified = True
        _add_auth_provider(user, AuthProvider.PHONE_OTP)

    session = await _issue_session(
        db, settings, user, user_agent=user_agent, ip_address=client_ip
    )
    await db.commit()
    return session


async def set_password(
    db: AsyncSession,
    *,
    user: User,
    new_password: str,
) -> None:
    validate_password_strength(new_password)
    user.password_hash = hash_password(new_password)
    _add_auth_provider(user, AuthProvider.PASSWORD)
    await db.commit()


async def login_renter_password(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    identifier: str,
    password: str,
    user_agent: str | None,
    client_ip: str | None,
) -> TokenSessionResponse:
    if client_ip:
        await consume_rate_limit(
            redis,
            bucket_key=f"login:ip:{client_ip}",
            capacity=20,
            refill_per_second=20 / 60.0,
        )
    user = await repository.get_user_by_identifier(db, identifier)
    if user is None or user.role_type != UserRoleType.RENTER.value:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid email/phone or password.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    _ensure_not_blocked(user)
    if user.locked_until is not None and user.locked_until > utc_now():
        raise AppError(
            ErrorCode.RATE_LIMITED,
            "Account temporarily locked due to repeated failed attempts.",
            details={"locked_until": user.locked_until.isoformat()},
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        )
    if not verify_password(password, user.password_hash):
        user.failed_login_attempts += 1
        if user.failed_login_attempts >= STAFF_MAX_FAILED_LOGINS:
            user.locked_until = utc_now() + timedelta(minutes=STAFF_LOCKOUT_MINUTES)
        await db.commit()
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid email/phone or password.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    user.failed_login_attempts = 0
    user.locked_until = None
    session = await _issue_session(
        db, settings, user, user_agent=user_agent, ip_address=client_ip
    )
    await db.commit()
    return session


async def refresh_session(
    db: AsyncSession,
    settings: Settings,
    *,
    raw_refresh_token: str,
    app_scope: Literal["renter", "staff"] | None = None,
    user_agent: str | None,
    client_ip: str | None,
    request_id: str | None,
) -> TokenSessionResponse:
    token_hash = hash_token(raw_refresh_token)
    token_row = await repository.get_refresh_token_by_hash(db, token_hash, for_update=True)
    if token_row is None:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid refresh token.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    # Reuse detection: if an already-used token is presented again, revoke the entire token family!
    if token_row.used_at is not None:
        revoked_count = await repository.revoke_token_family(db, token_row.family_id)
        await audit_service.log(
            db,
            token_row.user_id,
            "auth.refresh_reuse_detected",
            "refresh_token_family",
            token_row.family_id,
            after={"revoked_tokens": revoked_count},
            ip=client_ip,
            request_id=request_id,
        )
        await db.commit()
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Refresh token reuse detected. Session family has been revoked.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    if token_row.revoked_at is not None or token_row.expires_at <= utc_now():
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Refresh token is expired or revoked.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    user = await repository.get_user_by_id(db, token_row.user_id)
    if user is None:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "User account no longer active.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    _ensure_not_blocked(user)

    if app_scope == "renter" and user.role_type != UserRoleType.RENTER.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Staff sessions cannot be refreshed in the renter app.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    if app_scope == "staff" and user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Renter sessions cannot be refreshed in the staff console.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    token_row.used_at = utc_now()
    new_session = await _issue_session(
        db,
        settings,
        user,
        family_id=token_row.family_id,
        user_agent=user_agent,
        ip_address=client_ip,
    )
    new_row = await repository.get_refresh_token_by_hash(db, hash_token(new_session.refresh_token))
    if new_row is not None:
        token_row.replaced_by_id = new_row.id

    await db.commit()
    return new_session


async def logout(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    user: User | None,
    raw_refresh_token: str | None,
    revoke_all: bool,
) -> None:
    if revoke_all and user is not None:
        await repository.revoke_all_user_refresh_tokens(db, user.id)
        await _mark_sessions_revoked(redis, user.id, settings.jwt_access_ttl_min)
    elif raw_refresh_token:
        row = await repository.get_refresh_token_by_hash(db, hash_token(raw_refresh_token))
        if row is not None:
            await repository.revoke_token_family(db, row.family_id)
    await db.commit()


async def staff_login(
    db: AsyncSession,
    redis: Redis,
    *,
    email: str,
    password: str,
    client_ip: str | None,
) -> StaffLoginChallengeResponse:
    clean_email = email.lower().strip()
    if client_ip:
        await consume_rate_limit(
            redis,
            bucket_key=f"staff_login:ip:{client_ip}",
            capacity=15,
            refill_per_second=15 / 60.0,
        )
    await consume_rate_limit(
        redis,
        bucket_key=f"staff_login:email:{clean_email}",
        capacity=10,
        refill_per_second=10 / 60.0,
    )

    user = await repository.get_user_by_email(db, clean_email)
    if user is None or user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid staff credentials.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    _ensure_not_blocked(user)

    if user.locked_until is not None and user.locked_until > utc_now():
        raise AppError(
            ErrorCode.RATE_LIMITED,
            "Staff account temporarily locked after failed login attempts.",
            details={"locked_until": user.locked_until.isoformat()},
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
        )

    if not verify_password(password, user.password_hash):
        user.failed_login_attempts += 1
        if user.failed_login_attempts >= STAFF_MAX_FAILED_LOGINS:
            user.locked_until = utc_now() + timedelta(minutes=STAFF_LOCKOUT_MINUTES)
        await db.commit()
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid staff credentials.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    user.failed_login_attempts = 0
    user.locked_until = None
    await db.commit()

    totp = await repository.get_staff_totp(db, user.id)
    totp_enrolled = bool(totp is not None and totp.is_enabled)
    methods = ["totp", "email_otp"] if totp_enrolled else ["email_otp", "totp"]
    temp_token = create_temp_2fa_token(user.id)
    return StaffLoginChallengeResponse(
        two_factor_required=True,
        temp_token=temp_token,
        totp_enrolled=totp_enrolled,
        methods=methods,
    )


async def request_staff_2fa_email_code(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    temp_token: str,
    client_ip: str | None,
) -> None:
    payload = decode_jwt(temp_token, expected_type="2fa_temp")
    user_id = uuid.UUID(str(payload["sub"]))
    user = await repository.get_user_by_id(db, user_id)
    if user is None or user.role_type != UserRoleType.STAFF.value or not user.email:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid staff 2FA session.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    _ensure_not_blocked(user)

    code = await _store_and_limit_otp(
        redis, channel="staff_2fa", subject=str(user.id), client_ip=client_ip
    )
    await adapters.email.send_email(
        to=user.email,
        subject="SJB Venue Hub Staff 2FA Code",
        body_text=f"Your staff two-factor authentication code is {code}. It expires in 5 minutes.",
    )


async def verify_staff_2fa(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    *,
    temp_token: str,
    code: str,
    user_agent: str | None,
    client_ip: str | None,
    request_id: str | None,
) -> TokenSessionResponse:
    payload = decode_jwt(temp_token, expected_type="2fa_temp")
    user_id = uuid.UUID(str(payload["sub"]))
    user = await repository.get_user_by_id(db, user_id)
    if user is None or user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid staff 2FA session.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    _ensure_not_blocked(user)
    await consume_rate_limit(
        redis,
        bucket_key=f"staff_2fa_verify:user:{user.id}",
        capacity=20,
        refill_per_second=20 / 300.0,
    )

    clean_code = code.strip()
    verified = False

    # Local dev bypass allowed strictly when APP_ENV == local
    if settings.app_env == AppEnv.LOCAL and clean_code == "000000":
        verified = True

    if not verified:
        totp = await repository.get_staff_totp(db, user.id)
        if totp is not None and totp.is_enabled:
            secret = decrypt_secret(totp.encrypted_secret)
            if verify_totp_code(secret, clean_code):
                totp.last_used_at = utc_now()
                verified = True
            else:
                # Check one-time recovery codes
                code_hash = hash_token(clean_code.upper())
                if code_hash in (totp.recovery_codes_hashes or []):
                    totp.recovery_codes_hashes = [
                        h for h in totp.recovery_codes_hashes if h != code_hash
                    ]
                    totp.last_used_at = utc_now()
                    verified = True

    if not verified:
        # Fallback to email 2FA code if requested
        otp_raw = await redis.get(_otp_key("staff_2fa", str(user.id)))
        if otp_raw is not None:
            await _verify_stored_otp(
                redis, channel="staff_2fa", subject=str(user.id), code=clean_code
            )
            verified = True

    if not verified:
        raise AppError(
            ErrorCode.OTP_INVALID,
            "Invalid two-factor verification code.",
            status_code=status.HTTP_400_BAD_REQUEST,
        )

    session = await _issue_session(
        db, settings, user, user_agent=user_agent, ip_address=client_ip
    )
    await audit_service.log(
        db,
        user,
        "staff.login",
        "user",
        user.id,
        after={"email": user.email},
        ip=client_ip,
        request_id=request_id,
    )
    await db.commit()
    return session


async def enroll_staff_totp(
    db: AsyncSession,
    *,
    user: User,
) -> TotpEnrollResponse:
    if user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Only staff accounts can enroll TOTP.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    secret = generate_totp_secret()
    encrypted = encrypt_secret(secret)
    totp = await repository.get_staff_totp(db, user.id)
    if totp is None:
        totp = StaffTotp(
            user_id=user.id,
            encrypted_secret=encrypted,
            is_enabled=False,
            recovery_codes_hashes=[],
        )
        db.add(totp)
    else:
        totp.encrypted_secret = encrypted
        totp.is_enabled = False
        totp.confirmed_at = None

    await db.commit()
    uri = build_totp_provisioning_uri(secret, user.email or str(user.id))
    return TotpEnrollResponse(
        secret=secret,
        provisioning_uri=uri,
        qr_data_uri=generate_qr_data_uri(uri),
    )


async def confirm_staff_totp(
    db: AsyncSession,
    *,
    user: User,
    code: str,
    ip: str | None = None,
    request_id: str | None = None,
) -> TotpConfirmResponse:
    totp = await repository.get_staff_totp(db, user.id)
    if totp is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "TOTP enrollment has not been started.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    secret = decrypt_secret(totp.encrypted_secret)
    if not verify_totp_code(secret, code):
        raise AppError(
            ErrorCode.OTP_INVALID,
            "Invalid TOTP verification code.",
            status_code=status.HTTP_400_BAD_REQUEST,
        )

    raw_codes, hashed_codes = generate_recovery_codes(8)
    totp.is_enabled = True
    totp.confirmed_at = utc_now()
    totp.recovery_codes_hashes = hashed_codes
    await audit_service.log(
        db,
        user,
        "staff.totp.enabled",
        "staff_totp",
        totp.id,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return TotpConfirmResponse(enabled=True, recovery_codes=raw_codes)


async def request_staff_password_reset(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    email: str,
    client_ip: str | None,
) -> None:
    clean_email = email.lower().strip()
    user = await repository.get_user_by_email(db, clean_email)
    # Always rate-limit by email & IP, even if user doesn't exist, to prevent enumeration
    code = await _store_and_limit_otp(
        redis, channel="staff_reset", subject=clean_email, client_ip=client_ip
    )
    if user is not None and user.role_type == UserRoleType.STAFF.value and not user.is_blocked:
        await adapters.email.send_email(
            to=clean_email,
            subject="SJB Venue Hub Staff Password Reset",
            body_text=f"Your password reset OTP is {code}. It expires in 5 minutes.",
        )


async def confirm_staff_password_reset(
    db: AsyncSession,
    redis: Redis,
    *,
    email: str,
    code: str,
    new_password: str,
    ip: str | None,
    request_id: str | None,
) -> None:
    clean_email = email.lower().strip()
    validate_password_strength(new_password)
    await _verify_stored_otp(redis, channel="staff_reset", subject=clean_email, code=code)

    user = await repository.get_user_by_email(db, clean_email)
    if user is None or user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Staff account not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    _ensure_not_blocked(user)

    user.password_hash = hash_password(new_password)
    user.failed_login_attempts = 0
    user.locked_until = None
    await repository.revoke_all_user_refresh_tokens(db, user.id)
    await _mark_sessions_revoked(redis, user.id)
    await audit_service.log(
        db,
        user,
        "staff.password_reset",
        "user",
        user.id,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()


async def revoke_user_sessions(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    target_user_id: uuid.UUID,
    ip: str | None,
    request_id: str | None,
) -> int:
    target = await repository.get_user_by_id(db, target_user_id)
    if target is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Target user not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    revoked_count = await repository.revoke_all_user_refresh_tokens(db, target.id)
    await _mark_sessions_revoked(redis, target.id)
    await audit_service.log(
        db,
        actor,
        "admin.user.revoke_sessions",
        "user",
        target.id,
        after={"revoked_refresh_tokens": revoked_count},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return revoked_count


def _derive_default_sms_roles(
    *,
    staff_role: str | None,
    designation: str | None,
    department_code: str | None,
) -> list[str]:
    roles: list[str] = []
    desig_low = (designation or "").strip().lower()
    if staff_role == "principal" or "principal" in desig_low:
        roles.append("principal")
    if staff_role == "administration":
        roles.append("management")
    if department_code and ("hod" in desig_low or "head" in desig_low):
        roles.append("hod")
    return roles


def _normalize_sms_routing_roles(raw_roles: list[str] | None) -> list[str]:
    if not raw_roles:
        return []
    allowed = {"principal", "management", "hod"}
    out: list[str] = []
    for item in raw_roles:
        val = str(item).strip().lower()
        if val in allowed and val not in out:
            out.append(val)
    return out


async def _build_admin_user_reads(
    db: AsyncSession, users: list[User]
) -> list[AdminUserRead]:
    if not users:
        return []
    from sqlalchemy import func, select

    from app.core.models.bookings import Booking
    from app.core.models.content import Document
    from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment

    user_ids = [u.id for u in users]
    profiles = {
        p.user_id: p
        for p in (await db.execute(select(Profile).where(Profile.user_id.in_(user_ids))))
        .scalars()
        .all()
    }
    totps = {
        t.user_id: t.is_enabled
        for t in (await db.execute(select(StaffTotp).where(StaffTotp.user_id.in_(user_ids))))
        .scalars()
        .all()
    }
    role_rows = (
        await db.execute(
            select(UserRole.user_id, StaffRole.name)
            .join(StaffRole, StaffRole.id == UserRole.role_id)
            .where(UserRole.user_id.in_(user_ids))
        )
    ).all()
    role_by_user: dict[uuid.UUID, str] = {}
    for uid, role_name in role_rows:
        role_by_user.setdefault(uid, role_name)

    venue_rows = (
        await db.execute(
            select(UserVenueAssignment.user_id, UserVenueAssignment.venue_id).where(
                UserVenueAssignment.user_id.in_(user_ids)
            )
        )
    ).all()
    venues_by_user: dict[uuid.UUID, list[uuid.UUID]] = {}
    for uid, vid in venue_rows:
        venues_by_user.setdefault(uid, []).append(vid)

    doc_rows = (
        await db.execute(
            select(Document)
            .where(Document.user_id.in_(user_ids))
            .order_by(Document.created_at.desc())
        )
    ).scalars().all()
    docs_by_user: dict[uuid.UUID, list[AdminUserDocumentRead]] = {}
    for doc in doc_rows:
        if doc.user_id is None:
            continue
        docs_by_user.setdefault(doc.user_id, []).append(
            AdminUserDocumentRead(
                id=doc.id,
                kind=doc.kind,
                file_name=doc.filename,
                status=doc.status,
            )
        )

    booking_counts = {
        uid: int(cnt)
        for uid, cnt in (
            await db.execute(
                select(Booking.user_id, func.count(Booking.id))
                .where(Booking.user_id.in_(user_ids))
                .group_by(Booking.user_id)
            )
        ).all()
    }

    items: list[AdminUserRead] = []
    for u in users:
        prof = profiles.get(u.id)
        extra = prof.extra if prof and isinstance(prof.extra, dict) else {}
        staff_role = role_by_user.get(u.id)
        designation = str(extra.get("designation") or "").strip() or None
        department_code = str(extra.get("department_code") or "").strip().upper() or None
        raw_sms_roles = extra.get("sms_routing_roles")
        if isinstance(raw_sms_roles, list):
            sms_roles = _normalize_sms_routing_roles([str(r) for r in raw_sms_roles])
        elif u.role_type == UserRoleType.STAFF.value:
            sms_roles = _derive_default_sms_roles(
                staff_role=staff_role,
                designation=designation,
                department_code=department_code,
            )
        else:
            sms_roles = []
        block_reason = str(extra.get("block_reason") or "").strip() or None
        items.append(
            AdminUserRead(
                id=u.id,
                name=u.name,
                email=u.email,
                phone=u.phone,
                role_type=u.role_type,
                is_verified=u.is_verified,
                is_blocked=u.is_blocked,
                block_reason=block_reason,
                organisation_name=prof.organisation if prof else None,
                designation=designation,
                department_code=department_code,
                staff_role=staff_role,
                sms_routing_roles=sms_roles,
                assigned_venue_ids=venues_by_user.get(u.id, []),
                documents=docs_by_user.get(u.id, []),
                bookings_count=booking_counts.get(u.id, 0),
                totp_enabled=totps.get(u.id, False),
                created_at=u.created_at,
                updated_at=u.updated_at,
            )
        )
    return items


async def list_admin_users(
    db: AsyncSession, *, role_type: str | None = None
) -> AdminUserListResponse:
    norm_role = role_type.strip().lower() if role_type else None
    if norm_role and norm_role not in {UserRoleType.RENTER.value, UserRoleType.STAFF.value}:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "role_type must be 'renter' or 'staff'.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    users = await repository.list_users_for_admin(db, role_type=norm_role)
    return AdminUserListResponse(items=await _build_admin_user_reads(db, users))


async def create_admin_staff_user(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    actor_permissions: frozenset[str],
    payload: AdminStaffCreateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> AdminUserRead:
    from sqlalchemy import select

    from app.core.enums import PermissionCode, StaffRoleName
    from app.core.models.rbac import StaffRole
    from app.core.publishing import invalidate_caches
    from app.modules.notifications.hod_resolver import (
        normalize_e164_phone,
        sync_staff_contact_to_sms_routing,
    )
    from app.modules.rbac.service import invalidate_rbac_cache
    from app.modules.settings import service as settings_service

    clean_name = payload.name.strip()
    if not clean_name:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Full name is required.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    clean_email = str(payload.email).lower().strip() if payload.email else None
    norm_phone: str | None = None
    if payload.phone and payload.phone.strip():
        norm_phone = normalize_e164_phone(payload.phone.strip())
        if norm_phone is None:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                f"Invalid phone number: '{payload.phone.strip()}'. Use 10-digit or E.164 format.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )

    if not clean_email and not norm_phone:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Provide at least an email address or phone number.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    role_name = (payload.staff_role or StaffRoleName.VENUE_COORDINATOR.value).strip().lower()
    if (
        role_name in {StaffRoleName.SUPER_ADMIN.value, StaffRoleName.PRINCIPAL.value}
        and PermissionCode.ROLES_MANAGE.value not in actor_permissions
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Only Super Admin can assign Principal or Super Admin roles.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    role_row = (
        await db.execute(select(StaffRole).where(StaffRole.name == role_name))
    ).scalar_one_or_none()
    if role_row is None:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            f"Unknown staff role: '{role_name}'.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    if clean_email and await repository.get_user_by_email(db, clean_email) is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            f"An account with email '{clean_email}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        )
    if norm_phone and await repository.get_user_by_phone(db, norm_phone) is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            f"An account with phone '{norm_phone}' already exists.",
            status_code=status.HTTP_409_CONFLICT,
        )

    password_hash: str | None = None
    auth_providers: list[str] = []
    if payload.password:
        validate_password_strength(payload.password)
        password_hash = hash_password(payload.password)
        auth_providers.append(AuthProvider.PASSWORD.value)

    user = await repository.create_user_with_profile(
        db,
        name=clean_name,
        email=clean_email,
        phone=norm_phone,
        role_type=UserRoleType.STAFF.value,
        auth_providers=auth_providers,
        password_hash=password_hash,
        is_verified=True,
    )
    await repository.replace_user_primary_role(
        db, user_id=user.id, role_id=role_row.id, assigned_by=actor.id
    )
    if payload.assigned_venue_ids:
        await repository.replace_user_venue_assignments(
            db, user_id=user.id, venue_ids=payload.assigned_venue_ids
        )

    designation = (payload.designation or "").strip() or None
    dept_code = (payload.department_code or "").strip().upper() or None
    sms_roles = _normalize_sms_routing_roles(list(payload.sms_routing_roles))
    if not sms_roles and "sms_routing_roles" not in payload.model_fields_set:
        sms_roles = _derive_default_sms_roles(
            staff_role=role_name,
            designation=designation,
            department_code=dept_code,
        )

    profile = await repository.get_or_create_profile(db, user.id)
    extra = dict(profile.extra or {})
    if designation:
        extra["designation"] = designation
    if dept_code:
        extra["department_code"] = dept_code
    extra["sms_routing_roles"] = sms_roles
    profile.extra = extra
    await db.flush()

    updated_keys, updated_slugs = await sync_staff_contact_to_sms_routing(
        db,
        actor_id=actor.id,
        user_name=user.name,
        user_email=user.email,
        old_phone=None,
        new_phone=user.phone,
        old_sms_roles=set(),
        new_sms_roles=set(sms_roles),
        old_department_code=None,
        new_department_code=dept_code,
    )

    await audit_service.log(
        db,
        actor,
        "admin.staff.create",
        "user",
        user.id,
        after={
            "name": user.name,
            "email": user.email,
            "phone": user.phone,
            "designation": designation,
            "department_code": dept_code,
            "staff_role": role_name,
            "sms_routing_roles": sms_roles,
            "synced_settings": updated_keys,
            "synced_venues": updated_slugs,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_rbac_cache(redis)
    for key in set(updated_keys):
        await settings_service.invalidate_setting_cache(redis, key)
    if updated_slugs:
        await invalidate_caches(
            redis,
            exact_keys=["venues:list", *[f"venue:{s}" for s in set(updated_slugs)]],
            prefixes=["venues:list:"],
        )

    return (await _build_admin_user_reads(db, [user]))[0]


async def update_admin_user(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    actor_permissions: frozenset[str],
    target_user_id: uuid.UUID,
    payload: AdminUserUpdateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> AdminUserRead:
    from sqlalchemy import select

    from app.core.enums import PermissionCode, StaffRoleName
    from app.core.models.rbac import StaffRole, UserRole
    from app.core.publishing import invalidate_caches
    from app.modules.notifications.hod_resolver import (
        normalize_e164_phone,
        sync_staff_contact_to_sms_routing,
    )
    from app.modules.rbac.service import invalidate_rbac_cache
    from app.modules.settings import service as settings_service

    user = await repository.get_user_by_id(db, target_user_id)
    if user is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "User account not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    profile = await repository.get_or_create_profile(db, user.id)
    extra = dict(profile.extra or {})

    current_role_name = (
        await db.execute(
            select(StaffRole.name)
            .join(UserRole, UserRole.role_id == StaffRole.id)
            .where(UserRole.user_id == user.id)
        )
    ).scalar_one_or_none()

    old_phone = user.phone
    old_designation = str(extra.get("designation") or "").strip() or None
    old_dept = str(extra.get("department_code") or "").strip().upper() or None
    raw_old_sms = extra.get("sms_routing_roles")
    old_sms_roles = set(
        _normalize_sms_routing_roles([str(r) for r in raw_old_sms])
        if isinstance(raw_old_sms, list)
        else (
            _derive_default_sms_roles(
                staff_role=current_role_name,
                designation=old_designation,
                department_code=old_dept,
            )
            if user.role_type == UserRoleType.STAFF.value
            else []
        )
    )

    before_snapshot = {
        "name": user.name,
        "email": user.email,
        "phone": user.phone,
        "designation": old_designation,
        "department_code": old_dept,
        "staff_role": current_role_name,
        "sms_routing_roles": sorted(old_sms_roles),
        "is_verified": user.is_verified,
        "is_blocked": user.is_blocked,
    }

    if "name" in payload.model_fields_set and payload.name is not None:
        clean_name = payload.name.strip()
        if not clean_name:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Name cannot be empty.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        user.name = clean_name

    if "email" in payload.model_fields_set:
        clean_email = str(payload.email).lower().strip() if payload.email else None
        if clean_email:
            dup = await repository.get_user_by_email_excluding(
                db, clean_email, exclude_user_id=user.id
            )
            if dup is not None:
                raise AppError(
                    ErrorCode.CONFLICT,
                    f"Another account already uses email '{clean_email}'.",
                    status_code=status.HTTP_409_CONFLICT,
                )
        user.email = clean_email

    if "phone" in payload.model_fields_set:
        raw_phone = (payload.phone or "").strip()
        if raw_phone:
            norm_phone = normalize_e164_phone(raw_phone)
            if norm_phone is None:
                raise AppError(
                    ErrorCode.VALIDATION_ERROR,
                    f"Invalid phone number: '{raw_phone}'. Use 10-digit or E.164 format.",
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            dup = await repository.get_user_by_phone_excluding(
                db, norm_phone, exclude_user_id=user.id
            )
            if dup is not None:
                raise AppError(
                    ErrorCode.CONFLICT,
                    f"Another account already uses phone '{norm_phone}'.",
                    status_code=status.HTTP_409_CONFLICT,
                )
            user.phone = norm_phone
        else:
            user.phone = None

    new_role_name = current_role_name
    role_changed = False
    if "staff_role" in payload.model_fields_set and payload.staff_role is not None:
        req_role = payload.staff_role.strip().lower()
        if req_role != current_role_name:
            if PermissionCode.ROLES_MANAGE.value not in actor_permissions:
                raise AppError(
                    ErrorCode.FORBIDDEN,
                    "Only Super Admin can change staff roles.",
                    status_code=status.HTTP_403_FORBIDDEN,
                )
            role_row = (
                await db.execute(select(StaffRole).where(StaffRole.name == req_role))
            ).scalar_one_or_none()
            if role_row is None:
                raise AppError(
                    ErrorCode.VALIDATION_ERROR,
                    f"Unknown staff role: '{req_role}'.",
                    status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                )
            await repository.replace_user_primary_role(
                db, user_id=user.id, role_id=role_row.id, assigned_by=actor.id
            )
            new_role_name = req_role
            role_changed = True

    if "assigned_venue_ids" in payload.model_fields_set and payload.assigned_venue_ids is not None:
        await repository.replace_user_venue_assignments(
            db, user_id=user.id, venue_ids=payload.assigned_venue_ids
        )

    if "is_verified" in payload.model_fields_set and payload.is_verified is not None:
        user.is_verified = payload.is_verified

    if "is_blocked" in payload.model_fields_set and payload.is_blocked is not None:
        if payload.is_blocked and user.id == actor.id:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "You cannot block your own active account.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        user.is_blocked = payload.is_blocked
        if payload.is_blocked:
            await repository.revoke_all_user_refresh_tokens(db, user.id)
            await _mark_sessions_revoked(redis, user.id)
    if "block_reason" in payload.model_fields_set:
        if payload.block_reason and payload.block_reason.strip():
            extra["block_reason"] = payload.block_reason.strip()
        else:
            extra.pop("block_reason", None)

    new_designation = old_designation
    if "designation" in payload.model_fields_set:
        clean_desig = (payload.designation or "").strip()
        new_designation = clean_desig or None
        if new_designation:
            extra["designation"] = new_designation
        else:
            extra.pop("designation", None)

    new_dept = old_dept
    if "department_code" in payload.model_fields_set:
        clean_dept = (payload.department_code or "").strip().upper()
        new_dept = clean_dept or None
        if new_dept:
            extra["department_code"] = new_dept
        else:
            extra.pop("department_code", None)

    if "sms_routing_roles" in payload.model_fields_set and payload.sms_routing_roles is not None:
        new_sms_roles = _normalize_sms_routing_roles(list(payload.sms_routing_roles))
    elif role_changed or (
        "designation" in payload.model_fields_set and "sms_routing_roles" not in extra
    ):
        new_sms_roles = sorted(old_sms_roles)
        if new_role_name == StaffRoleName.PRINCIPAL.value and "principal" not in new_sms_roles:
            new_sms_roles.append("principal")
    else:
        new_sms_roles = sorted(old_sms_roles)

    extra["sms_routing_roles"] = new_sms_roles
    profile.extra = extra
    await db.flush()

    updated_keys: list[str] = []
    updated_slugs: list[str] = []
    if user.role_type == UserRoleType.STAFF.value:
        effective_sms_roles = set() if user.is_blocked else set(new_sms_roles)
        updated_keys, updated_slugs = await sync_staff_contact_to_sms_routing(
            db,
            actor_id=actor.id,
            user_name=user.name,
            user_email=user.email,
            old_phone=old_phone,
            new_phone=user.phone,
            old_sms_roles=old_sms_roles,
            new_sms_roles=effective_sms_roles,
            old_department_code=old_dept,
            new_department_code=new_dept,
        )

    await audit_service.log(
        db,
        actor,
        "admin.user.update",
        "user",
        user.id,
        before=before_snapshot,
        after={
            "name": user.name,
            "email": user.email,
            "phone": user.phone,
            "designation": new_designation,
            "department_code": new_dept,
            "staff_role": new_role_name,
            "sms_routing_roles": new_sms_roles,
            "is_verified": user.is_verified,
            "is_blocked": user.is_blocked,
            "synced_settings": updated_keys,
            "synced_venues": updated_slugs,
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_rbac_cache(redis)
    for key in set(updated_keys):
        await settings_service.invalidate_setting_cache(redis, key)
    if updated_slugs:
        await invalidate_caches(
            redis,
            exact_keys=["venues:list", *[f"venue:{s}" for s in set(updated_slugs)]],
            prefixes=["venues:list:"],
        )

    return (await _build_admin_user_reads(db, [user]))[0]



MAX_ME_MEDIA_BYTES = 10 * 1024 * 1024
_MIME_TO_EXT: dict[str, str] = {
    "image/jpeg": "jpg",
    "image/png": "png",
    "image/webp": "webp",
    "image/avif": "avif",
}
_RESERVED_PROFILE_EXTRA_KEYS: frozenset[str] = frozenset(
    {"notification_preferences", "devices", "staff_saved_views"}
)


def _profile_to_read(user: User, profile: Profile) -> ProfileRead:
    public_extra = {
        k: v
        for k, v in (profile.extra or {}).items()
        if k not in {"devices", "staff_saved_views"}
    }
    return ProfileRead(
        id=user.id,
        email=user.email,
        full_name=user.name,
        phone=user.phone,
        role_type=user.role_type,
        renter_type=user.renter_type,
        is_verified=user.is_verified,
        photo_url=profile.photo_url,
        banner_url=profile.banner_url,
        profession=profile.profession,
        organisation=profile.organisation,
        org_description=profile.org_description,
        gstin=profile.gstin,
        billing_state_code=profile.billing_state_code,
        billing_state_name=profile.billing_state_name,
        billing_address=profile.billing_address,
        extra=public_extra,
        created_at=profile.created_at,
        updated_at=profile.updated_at,
    )


async def get_my_profile(db: AsyncSession, *, user: User) -> ProfileRead:
    existing = await repository.get_profile_by_user_id(db, user.id)
    if existing is None:
        existing = await repository.get_or_create_profile(db, user.id)
        await db.commit()
        await db.refresh(existing)
    return _profile_to_read(user, existing)


async def update_my_profile(
    db: AsyncSession,
    *,
    user: User,
    payload: ProfileUpdateRequest,
) -> ProfileRead:
    profile = await repository.get_or_create_profile(db, user.id)
    data = payload.model_dump(exclude_unset=True)

    if "full_name" in data and data["full_name"] is not None:
        clean_name = str(data["full_name"]).strip()
        if not clean_name:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "full_name must not be empty.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        user.name = clean_name

    if "phone" in data:
        new_phone = data["phone"]
        if new_phone is not None:
            conflict = await repository.get_user_by_phone_excluding(
                db, new_phone, exclude_user_id=user.id
            )
            if conflict is not None:
                raise AppError(
                    ErrorCode.CONFLICT,
                    "This phone number is already linked to another account.",
                    status_code=status.HTTP_409_CONFLICT,
                )
        user.phone = new_phone

    if (
        "renter_type" in data
        and data["renter_type"] is not None
        and user.role_type == UserRoleType.RENTER.value
    ):
        rt = data["renter_type"]
        user.renter_type = rt.value if hasattr(rt, "value") else str(rt)

    for field in (
        "photo_url",
        "banner_url",
        "profession",
        "organisation",
        "org_description",
        "gstin",
        "billing_state_code",
        "billing_state_name",
        "billing_address",
    ):
        if field in data:
            val = data[field]
            setattr(profile, field, val.strip() if isinstance(val, str) and val.strip() else None)

    if "gstin" in data and profile.gstin and "billing_state_code" not in data:
        code = profile.gstin[:2]
        if code in INDIAN_STATE_CODES:
            profile.billing_state_code = code
            if "billing_state_name" not in data:
                profile.billing_state_name = INDIAN_STATE_CODES[code]
    elif profile.billing_state_code and not profile.billing_state_name:
        inferred_state = INDIAN_STATE_CODES.get(profile.billing_state_code.strip())
        if inferred_state:
            profile.billing_state_name = inferred_state

    if "extra" in data and data["extra"] is not None:
        merged_extra = dict(profile.extra or {})
        for k, v in data["extra"].items():
            if k not in _RESERVED_PROFILE_EXTRA_KEYS:
                merged_extra[k] = v
        profile.extra = merged_extra

    await db.commit()
    await db.refresh(user)
    await db.refresh(profile)
    return _profile_to_read(user, profile)


async def presign_me_media(
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    payload: MeMediaPresignRequest,
) -> MediaPresignResponse:
    mime = payload.mime.lower().strip()
    if mime == "image/jpg":
        mime = "image/jpeg"
    if mime not in ALLOWED_IMAGE_MIMES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            f"Unsupported image MIME type '{mime}'. Allowed: JPEG, PNG, WebP, AVIF.",
            details={"mime": mime, "allowed": sorted(ALLOWED_IMAGE_MIMES)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if payload.size_bytes > MAX_ME_MEDIA_BYTES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Image size exceeds 10 MB limit.",
            details={"size_bytes": payload.size_bytes, "max_bytes": MAX_ME_MEDIA_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    ext = _MIME_TO_EXT.get(mime, "webp")
    key = f"users/{user.id}/{payload.purpose}/{new_uuid7()}.{ext}"
    presigned = await adapters.storage.presign_put(
        bucket=settings.s3_bucket,
        key=key,
        content_type=mime,
        expires_in=900,
    )
    return MediaPresignResponse(
        upload_url=presigned.upload_url,
        storage_key=presigned.storage_key,
        bucket=presigned.bucket,
        public_url=presigned.public_url,
        headers=presigned.headers,
        expires_in=presigned.expires_in,
    )


async def _process_and_save_me_media(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    raw_bytes: bytes,
    purpose: MeMediaPurpose,
    alt_text: str | None = None,
) -> MeMediaCompleteResponse:
    if len(raw_bytes) > MAX_ME_MEDIA_BYTES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Image size exceeds 10 MB limit.",
            details={"size_bytes": len(raw_bytes), "max_bytes": MAX_ME_MEDIA_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    min_side = 64 if purpose == "profile_photo" else 128
    processed = await process_image_to_storage(
        raw_bytes,
        prefix_key=f"media/users/{user.id}/{purpose}",
        storage=adapters.storage,
        bucket=settings.s3_bucket,
        min_long_side=min_side,
        alt_text=alt_text,
    )
    chosen_url = (
        str(processed.url_variants["card"])
        if purpose == "profile_photo"
        else str(processed.url_variants["hero"])
    )
    profile = await repository.get_or_create_profile(db, user.id)
    if purpose == "profile_photo":
        profile.photo_url = chosen_url
    else:
        profile.banner_url = chosen_url
    await db.commit()
    return MeMediaCompleteResponse(
        url=chosen_url,
        purpose=purpose,
        url_variants=processed.url_variants,
    )


async def complete_me_media(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    payload: MeMediaCompleteRequest,
) -> MeMediaCompleteResponse:
    expected_prefix = f"users/{user.id}/"
    clean_key = payload.storage_key.lstrip("/")
    if (
        not clean_key.startswith(expected_prefix)
        or ".." in clean_key.split("/")
        or "\\" in clean_key
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Storage key does not belong to the authenticated user.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    try:
        raw_bytes = await adapters.storage.get_bytes(
            bucket=settings.s3_bucket, key=clean_key
        )
    except Exception as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded image object not found in storage.",
            details={"storage_key": clean_key},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    return await _process_and_save_me_media(
        db,
        adapters=adapters,
        settings=settings,
        user=user,
        raw_bytes=raw_bytes,
        purpose=payload.purpose,
        alt_text=payload.alt_text,
    )


async def upload_me_media_direct(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    raw_bytes: bytes,
    content_type: str | None,
    purpose: MeMediaPurpose,
    alt_text: str | None = None,
) -> MeMediaCompleteResponse:
    if content_type:
        ct = content_type.lower().strip().split(";")[0]
        if ct == "image/jpg":
            ct = "image/jpeg"
        if ct not in ALLOWED_IMAGE_MIMES and ct != "application/octet-stream":
            raise AppError(
                ErrorCode.UPLOAD_INVALID,
                f"Unsupported image MIME type '{ct}'.",
                details={"mime": ct, "allowed": sorted(ALLOWED_IMAGE_MIMES)},
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
    return await _process_and_save_me_media(
        db,
        adapters=adapters,
        settings=settings,
        user=user,
        raw_bytes=raw_bytes,
        purpose=purpose,
        alt_text=alt_text,
    )
