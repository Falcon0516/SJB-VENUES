"""Security primitives: Argon2id passwords, JWTs, HMAC OTPs, TOTP, and encryption."""

import base64
import hashlib
import hmac
import io
import re
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
import pyotp
import qrcode
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError
from cryptography.fernet import Fernet, InvalidToken
from fastapi import status

from app.core.config import get_settings
from app.core.database import new_uuid7
from app.core.enums import ErrorCode
from app.core.errors import AppError

_password_hasher = PasswordHasher(
    time_cost=3,
    memory_cost=65536,
    parallelism=4,
)


def constant_time_equals(a: str, b: str) -> bool:
    return hmac.compare_digest(a.encode("utf-8"), b.encode("utf-8"))


def validate_password_strength(password: str) -> None:
    """Enforce strong password rules for renters and staff."""
    errors: list[str] = []
    if len(password) < 8 or len(password) > 128:
        errors.append("Password must be between 8 and 128 characters.")
    if not re.search(r"[A-Z]", password):
        errors.append("Password must include at least one uppercase letter.")
    if not re.search(r"[a-z]", password):
        errors.append("Password must include at least one lowercase letter.")
    if not re.search(r"\d", password):
        errors.append("Password must include at least one digit.")
    if errors:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Password does not meet strength requirements.",
            details={"reasons": errors},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )


def hash_password(password: str) -> str:
    return _password_hasher.hash(password)


def verify_password(password: str, password_hash: str | None) -> bool:
    if not password_hash:
        return False
    try:
        return _password_hasher.verify(password_hash, password)
    except (VerifyMismatchError, InvalidHashError):
        return False


def generate_otp_code(length: int = 6) -> str:
    upper = 10**length
    value = secrets.randbelow(upper)
    return f"{value:0{length}d}"


def hash_otp(otp_code: str, subject: str) -> str:
    settings = get_settings()
    msg = f"{subject.lower().strip()}:{otp_code}".encode()
    return hmac.new(settings.secret_key.encode("utf-8"), msg, hashlib.sha256).hexdigest()


def verify_otp_hash(otp_code: str, subject: str, expected_hash: str) -> bool:
    actual = hash_otp(otp_code, subject)
    return constant_time_equals(actual, expected_hash)


def hash_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def generate_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def create_access_token(
    user_id: uuid.UUID,
    role_type: str,
    *,
    session_family_id: uuid.UUID | None = None,
    ttl_minutes: int | None = None,
) -> tuple[str, datetime]:
    settings = get_settings()
    now = datetime.now(UTC)
    exp = now + timedelta(minutes=ttl_minutes or settings.jwt_access_ttl_min)
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "role_type": role_type,
        "type": "access",
        "jti": str(new_uuid7()),
        "iat": int(now.timestamp()),
        "iat_us": int(now.timestamp() * 1_000_000),
        "exp": int(exp.timestamp()),
    }
    if session_family_id is not None:
        payload["fid"] = str(session_family_id)
    token = jwt.encode(payload, settings.secret_key, algorithm="HS256")
    return token, exp


def create_temp_2fa_token(user_id: uuid.UUID, ttl_minutes: int = 5) -> str:
    settings = get_settings()
    now = datetime.now(UTC)
    exp = now + timedelta(minutes=ttl_minutes)
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "type": "2fa_temp",
        "jti": str(new_uuid7()),
        "iat": int(now.timestamp()),
        "exp": int(exp.timestamp()),
    }
    return jwt.encode(payload, settings.secret_key, algorithm="HS256")


def decode_jwt(token: str, expected_type: str = "access") -> dict[str, Any]:
    settings = get_settings()
    try:
        payload = jwt.decode(token, settings.secret_key, algorithms=["HS256"])
    except jwt.ExpiredSignatureError as exc:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Authentication token has expired.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        ) from exc
    except jwt.InvalidTokenError as exc:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Invalid authentication token.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        ) from exc

    if payload.get("type") != expected_type:
        if expected_type == "access" and payload.get("type") == "2fa_temp":
            raise AppError(
                ErrorCode.TWO_FACTOR_REQUIRED,
                "Two-factor authentication verification is required.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Token type mismatch.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )
    return dict(payload)


def _get_fernet() -> Fernet:
    settings = get_settings()
    if settings.encryption_key:
        key_bytes = settings.encryption_key.encode("utf-8")
    else:
        digest = hashlib.sha256(settings.secret_key.encode("utf-8")).digest()
        key_bytes = base64.urlsafe_b64encode(digest)
    return Fernet(key_bytes)


def encrypt_secret(plaintext: str) -> str:
    return _get_fernet().encrypt(plaintext.encode("utf-8")).decode("utf-8")


def decrypt_secret(ciphertext: str) -> str:
    try:
        return _get_fernet().decrypt(ciphertext.encode("utf-8")).decode("utf-8")
    except InvalidToken as exc:
        raise AppError(
            ErrorCode.INTERNAL_ERROR,
            "Unable to decrypt stored secret.",
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        ) from exc


def generate_totp_secret() -> str:
    return pyotp.random_base32()


def build_totp_provisioning_uri(secret: str, account_name: str) -> str:
    settings = get_settings()
    totp = pyotp.TOTP(secret)
    return totp.provisioning_uri(name=account_name, issuer_name=settings.staff_totp_issuer)


def generate_qr_data_uri(provisioning_uri: str) -> str:
    img = qrcode.make(provisioning_uri)
    buf = io.BytesIO()
    img.save(buf)
    encoded = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:image/png;base64,{encoded}"


def verify_totp_code(secret: str, code: str) -> bool:
    totp = pyotp.TOTP(secret)
    return bool(totp.verify(code.strip(), valid_window=1))


def generate_recovery_codes(count: int = 8) -> tuple[list[str], list[str]]:
    raw_codes: list[str] = []
    hashed_codes: list[str] = []
    for _ in range(count):
        part1 = secrets.token_hex(2).upper()
        part2 = secrets.token_hex(2).upper()
        code = f"{part1}-{part2}"
        raw_codes.append(code)
        hashed_codes.append(hash_token(code))
    return raw_codes, hashed_codes
