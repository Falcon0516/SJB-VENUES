"""FastAPI authentication dependencies (get_current_user, get_renter_user, optional user)."""

import uuid

from fastapi import Depends, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import ErrorCode, UserRoleType
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.redis import get_redis
from app.core.security import decode_jwt
from app.modules.auth import repository

_bearer_scheme = HTTPBearer(auto_error=False)


def user_revoked_after_key(user_id: uuid.UUID) -> str:
    return f"auth:revoked_after:{user_id}"


async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> User:
    if credentials is None or not credentials.credentials:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Authentication credentials were not provided.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    payload = decode_jwt(credentials.credentials, expected_type="access")
    try:
        user_id = uuid.UUID(str(payload["sub"]))
    except (KeyError, ValueError) as exc:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "Malformed authentication token subject.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        ) from exc

    revoked_after_raw = await redis.get(user_revoked_after_key(user_id))
    if revoked_after_raw is not None:
        revoked_val = int(revoked_after_raw)
        # Support both legacy second-precision values and microsecond-precision values
        revoked_after_us = revoked_val * 1_000_000 if revoked_val < 10**12 else revoked_val
        token_iat_us = (
            int(payload["iat_us"])
            if "iat_us" in payload
            else int(payload.get("iat", 0)) * 1_000_000
        )
        if token_iat_us <= revoked_after_us:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Session has been revoked. Please sign in again.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )

    user = await repository.get_user_by_id(db, user_id)
    if user is None:
        raise AppError(
            ErrorCode.UNAUTHENTICATED,
            "User account does not exist or is archived.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )

    if user.is_blocked:
        raise AppError(
            ErrorCode.ACCOUNT_BLOCKED,
            "Your account has been blocked. Contact college administration.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    return user


async def get_renter_user(
    user: User = Depends(get_current_user),
) -> User:
    """Require an authenticated renter account; rejects staff tokens with 403 FORBIDDEN."""
    if user.role_type != UserRoleType.RENTER.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Renter account required.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    return user


async def get_optional_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> User | None:
    if credentials is None or not credentials.credentials:
        return None
    return await get_current_user(credentials=credentials, db=db, redis=redis)
