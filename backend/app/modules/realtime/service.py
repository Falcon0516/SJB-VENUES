"""Realtime SSE stream token management, permission-scoped Redis pub/sub, and Last-Event-ID replay."""

import asyncio
import json
import secrets
import time
import uuid
from collections.abc import AsyncGenerator, Awaitable
from dataclasses import dataclass
from datetime import timedelta
from typing import Any, cast

from fastapi import Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.enums import ErrorCode, PermissionCode, UserRoleType
from app.core.errors import AppError
from app.core.events import STAFF_EVENTS_CHANNEL
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.security import decode_jwt
from app.core.time import utc_now
from app.modules.auth import repository as auth_repo
from app.modules.auth.deps import user_revoked_after_key
from app.modules.rbac import service as rbac_service
from app.modules.rbac.deps import StaffContext
from app.modules.realtime.schemas import StreamTokenResponse

logger = get_logger("app.modules.realtime")

STREAM_TOKEN_TTL_SECONDS = 120
HEARTBEAT_INTERVAL_SECONDS = 20.0
HISTORY_LIST_KEY = "sjb:staff_events:history"
HISTORY_SEQ_KEY = "sjb:staff_events:seq"
STREAM_TOKEN_INDEX_KEY = "realtime:stream_tokens:index"
HISTORY_MAX_ITEMS = 500
HISTORY_TTL_SECONDS = 3600

SCOPE_CHANNELS: dict[str, str] = {
    "bookings": "sjb:staff_events:scope:bookings",
    "calendar": "sjb:staff_events:scope:calendar",
    "payments": "sjb:staff_events:scope:payments",
    "notifications": "sjb:staff_events:scope:notifications",
}

CANONICAL_EVENTS: dict[str, tuple[str, tuple[str, ...]]] = {
    "request.created": ("bookings", (PermissionCode.BOOKINGS_VIEW.value,)),
    "request.updated": ("bookings", (PermissionCode.BOOKINGS_VIEW.value,)),
    "request.decided": ("bookings", (PermissionCode.BOOKINGS_VIEW.value,)),
    "calendar.changed": (
        "calendar",
        (PermissionCode.BOOKINGS_VIEW.value, PermissionCode.VENUES_VIEW.value),
    ),
    "payment.captured": (
        "payments",
        (PermissionCode.PAYMENTS_VIEW.value, PermissionCode.BOOKINGS_VIEW.value),
    ),
    "notification.created": ("notifications", ()),
}


@dataclass(slots=True)
class StreamIdentity:
    user_id: uuid.UUID
    roles: frozenset[str]
    permissions: frozenset[str]
    assigned_venue_ids: frozenset[uuid.UUID] | None


def _stream_token_key(token: str) -> str:
    return f"realtime:stream_token:{token}"


async def issue_stream_token(
    redis: Redis,
    settings: Settings,
    *,
    staff: StaffContext,
) -> StreamTokenResponse:
    token = secrets.token_urlsafe(32)
    now = utc_now()
    expires_at = now + timedelta(seconds=STREAM_TOKEN_TTL_SECONDS)
    record = {
        "user_id": str(staff.user.id),
        "roles": staff.roles,
        "permissions": sorted(staff.permissions),
        "assigned_venue_ids": (
            [str(v) for v in staff.assigned_venue_ids]
            if staff.assigned_venue_ids is not None
            else None
        ),
        "issued_at": now.isoformat(),
        "expires_at": expires_at.isoformat(),
    }
    key = _stream_token_key(token)
    await redis.set(key, json.dumps(record), ex=STREAM_TOKEN_TTL_SECONDS)
    await redis.zadd(STREAM_TOKEN_INDEX_KEY, {key: expires_at.timestamp()})
    await redis.expire(STREAM_TOKEN_INDEX_KEY, STREAM_TOKEN_TTL_SECONDS * 4)

    return StreamTokenResponse(
        token=token,
        expires_in=STREAM_TOKEN_TTL_SECONDS,
        expires_at=expires_at,
        stream_url=f"{settings.api_prefix}/staff/stream?token={token}",
    )


async def issue_renter_stream_token(
    redis: Redis,
    settings: Settings,
    *,
    user: User,
) -> StreamTokenResponse:
    """Mint a 120-second single-purpose SSE stream token scoped to an authenticated renter."""
    token = secrets.token_urlsafe(32)
    now = utc_now()
    expires_at = now + timedelta(seconds=STREAM_TOKEN_TTL_SECONDS)
    record = {
        "user_id": str(user.id),
        "role_type": UserRoleType.RENTER.value,
        "issued_at": now.isoformat(),
        "expires_at": expires_at.isoformat(),
    }
    key = _stream_token_key(token)
    await redis.set(key, json.dumps(record), ex=STREAM_TOKEN_TTL_SECONDS)
    await redis.zadd(STREAM_TOKEN_INDEX_KEY, {key: expires_at.timestamp()})
    await redis.expire(STREAM_TOKEN_INDEX_KEY, STREAM_TOKEN_TTL_SECONDS * 4)

    return StreamTokenResponse(
        token=token,
        expires_in=STREAM_TOKEN_TTL_SECONDS,
        expires_at=expires_at,
        stream_url=f"{settings.api_prefix}/me/stream?token={token}",
    )


async def authenticate_stream_connection(
    *,
    db: AsyncSession,
    redis: Redis,
    stream_token: str | None,
    authorization_header: str | None,
) -> StreamIdentity:
    if stream_token:
        raw = await redis.get(_stream_token_key(stream_token))
        if raw is None:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Invalid or expired realtime stream token.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        data = json.loads(raw)
        user_id = uuid.UUID(str(data["user_id"]))
        # Verify user still exists and isn't blocked or revoked
        user = await auth_repo.get_user_by_id(db, user_id)
        if user is None or user.role_type != UserRoleType.STAFF.value:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Stream token user is no longer active.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        if user.is_blocked:
            raise AppError(
                ErrorCode.ACCOUNT_BLOCKED,
                "Your account has been blocked.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        assigned_raw = data.get("assigned_venue_ids")
        assigned = (
            frozenset(uuid.UUID(str(v)) for v in assigned_raw)
            if isinstance(assigned_raw, list)
            else None
        )
        return StreamIdentity(
            user_id=user_id,
            roles=frozenset(str(r) for r in data.get("roles", [])),
            permissions=frozenset(str(p) for p in data.get("permissions", [])),
            assigned_venue_ids=assigned,
        )

    if authorization_header and authorization_header.lower().startswith("bearer "):
        jwt_tok = authorization_header[7:].strip()
        payload = decode_jwt(jwt_tok, expected_type="access")
        try:
            user_id = uuid.UUID(str(payload["sub"]))
        except (KeyError, ValueError) as exc:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Malformed authentication token.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            ) from exc
        revoked_after_raw = await redis.get(user_revoked_after_key(user_id))
        if revoked_after_raw is not None:
            revoked_val = int(revoked_after_raw)
            revoked_after_us = revoked_val * 1_000_000 if revoked_val < 10**12 else revoked_val
            token_iat_us = (
                int(payload["iat_us"])
                if "iat_us" in payload
                else int(payload.get("iat", 0)) * 1_000_000
            )
            if token_iat_us <= revoked_after_us:
                raise AppError(
                    ErrorCode.UNAUTHENTICATED,
                    "Session has been revoked.",
                    status_code=status.HTTP_401_UNAUTHORIZED,
                )
        user = await auth_repo.get_user_by_id(db, user_id)
        if user is None:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "User account does not exist.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        if user.is_blocked:
            raise AppError(
                ErrorCode.ACCOUNT_BLOCKED,
                "Your account has been blocked.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        if user.role_type != UserRoleType.STAFF.value:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "Staff account required for realtime stream.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        roles, perms, assigned_list = await rbac_service.get_effective_access(db, redis, user.id)
        return StreamIdentity(
            user_id=user.id,
            roles=frozenset(roles),
            permissions=perms,
            assigned_venue_ids=(
                frozenset(assigned_list) if assigned_list is not None else None
            ),
        )

    raise AppError(
        ErrorCode.UNAUTHENTICATED,
        "Provide a short-lived stream token or bearer token.",
        status_code=status.HTTP_401_UNAUTHORIZED,
    )


async def authenticate_renter_stream_connection(
    *,
    db: AsyncSession,
    redis: Redis,
    stream_token: str | None,
    authorization_header: str | None,
) -> StreamIdentity:
    """Authenticate an SSE connection for a renter via short-lived stream token or Bearer JWT."""
    if stream_token:
        raw = await redis.get(_stream_token_key(stream_token))
        if raw is None:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Invalid or expired realtime stream token.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        data = json.loads(raw)
        if data.get("role_type") != UserRoleType.RENTER.value:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "Renter stream token required.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        user_id = uuid.UUID(str(data["user_id"]))
        user = await auth_repo.get_user_by_id(db, user_id)
        if user is None or user.role_type != UserRoleType.RENTER.value:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Stream token user is no longer active.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        if user.is_blocked:
            raise AppError(
                ErrorCode.ACCOUNT_BLOCKED,
                "Your account has been blocked.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        return StreamIdentity(
            user_id=user.id,
            roles=frozenset({UserRoleType.RENTER.value}),
            permissions=frozenset(),
            assigned_venue_ids=None,
        )

    if authorization_header and authorization_header.lower().startswith("bearer "):
        jwt_tok = authorization_header[7:].strip()
        payload = decode_jwt(jwt_tok, expected_type="access")
        try:
            user_id = uuid.UUID(str(payload["sub"]))
        except (KeyError, ValueError) as exc:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "Malformed authentication token.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            ) from exc
        revoked_after_raw = await redis.get(user_revoked_after_key(user_id))
        if revoked_after_raw is not None:
            revoked_val = int(revoked_after_raw)
            revoked_after_us = revoked_val * 1_000_000 if revoked_val < 10**12 else revoked_val
            token_iat_us = (
                int(payload["iat_us"])
                if "iat_us" in payload
                else int(payload.get("iat", 0)) * 1_000_000
            )
            if token_iat_us <= revoked_after_us:
                raise AppError(
                    ErrorCode.UNAUTHENTICATED,
                    "Session has been revoked.",
                    status_code=status.HTTP_401_UNAUTHORIZED,
                )
        user = await auth_repo.get_user_by_id(db, user_id)
        if user is None:
            raise AppError(
                ErrorCode.UNAUTHENTICATED,
                "User account does not exist.",
                status_code=status.HTTP_401_UNAUTHORIZED,
            )
        if user.is_blocked:
            raise AppError(
                ErrorCode.ACCOUNT_BLOCKED,
                "Your account has been blocked.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        if user.role_type != UserRoleType.RENTER.value:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "Renter account required for renter realtime stream.",
                status_code=status.HTTP_403_FORBIDDEN,
            )
        return StreamIdentity(
            user_id=user.id,
            roles=frozenset({UserRoleType.RENTER.value}),
            permissions=frozenset(),
            assigned_venue_ids=None,
        )

    raise AppError(
        ErrorCode.UNAUTHENTICATED,
        "Provide a short-lived stream token or bearer token.",
        status_code=status.HTTP_401_UNAUTHORIZED,
    )


def permitted_channels_for_identity(identity: StreamIdentity) -> list[str]:
    if UserRoleType.RENTER.value in identity.roles:
        return [SCOPE_CHANNELS["notifications"]]
    channels: list[str] = [SCOPE_CHANNELS["notifications"], STAFF_EVENTS_CHANNEL]
    if PermissionCode.BOOKINGS_VIEW.value in identity.permissions:
        channels.append(SCOPE_CHANNELS["bookings"])
        channels.append(SCOPE_CHANNELS["calendar"])
    elif PermissionCode.VENUES_VIEW.value in identity.permissions:
        channels.append(SCOPE_CHANNELS["calendar"])
    if (
        PermissionCode.PAYMENTS_VIEW.value in identity.permissions
        or PermissionCode.BOOKINGS_VIEW.value in identity.permissions
    ):
        channels.append(SCOPE_CHANNELS["payments"])
    return sorted(set(channels))


def is_event_permitted(identity: StreamIdentity, envelope: dict[str, Any]) -> bool:
    event_name = str(envelope.get("event") or "")
    payload = envelope.get("payload")
    payload_dict = payload if isinstance(payload, dict) else {}

    if UserRoleType.RENTER.value in identity.roles:
        return str(payload_dict.get("target_user_id") or "") == str(identity.user_id)

    mapping = CANONICAL_EVENTS.get(event_name)
    if mapping is not None:
        _scope, required_any = mapping
        if required_any and not (identity.permissions & set(required_any)):
            return False

    # Enforce venue_coordinator venue scope if event carries a venue_id
    if identity.assigned_venue_ids is not None and payload_dict.get("venue_id"):
        try:
            ev_venue_id = uuid.UUID(str(payload_dict["venue_id"]))
            if ev_venue_id not in identity.assigned_venue_ids:
                return False
        except ValueError:
            pass

    # Targeted notification filtering
    target_user_id = payload_dict.get("target_user_id")
    if target_user_id and str(target_user_id) != str(identity.user_id):
        return False
    target_role = payload_dict.get("target_role")
    return not (target_role and str(target_role) not in identity.roles)


async def publish_staff_event(
    redis: Redis,
    *,
    event_type: str,
    payload: dict[str, Any],
    actor_id: uuid.UUID | None = None,
) -> int:
    """Publish a permission-scoped realtime event with monotonic ID and replay ring buffer."""
    event_id = int(await redis.incr(HISTORY_SEQ_KEY))
    scope, _perms = CANONICAL_EVENTS.get(event_type, ("notifications", ()))
    envelope = {
        "id": event_id,
        "event": event_type,
        "scope": scope,
        "payload": payload,
        "actor_id": str(actor_id) if actor_id else None,
        "occurred_at": utc_now().isoformat(),
    }
    serialized = json.dumps(envelope, default=str)
    await cast(Awaitable[int], redis.lpush(HISTORY_LIST_KEY, serialized))
    await cast(Awaitable[bool], redis.ltrim(HISTORY_LIST_KEY, 0, HISTORY_MAX_ITEMS - 1))
    await redis.expire(HISTORY_LIST_KEY, HISTORY_TTL_SECONDS)
    await redis.publish(SCOPE_CHANNELS[scope], serialized)
    return event_id


async def _replay_missed_events(
    redis: Redis,
    *,
    identity: StreamIdentity,
    last_event_id: int,
) -> list[dict[str, Any]]:
    raw_items = await cast(
        Awaitable[list[str]], redis.lrange(HISTORY_LIST_KEY, 0, HISTORY_MAX_ITEMS - 1)
    )
    missed: list[dict[str, Any]] = []
    for raw in reversed(raw_items):
        try:
            env = json.loads(raw)
            ev_id = int(env.get("id", 0))
        except Exception:
            continue
        if ev_id > last_event_id and is_event_permitted(identity, env):
            missed.append(env)
    return missed


def format_sse_event(envelope: dict[str, Any]) -> str:
    ev_id = envelope.get("id")
    ev_name = str(envelope.get("event", "message"))
    data = json.dumps(envelope, default=str)
    lines: list[str] = []
    if ev_id is not None:
        lines.append(f"id: {ev_id}")
    lines.append(f"event: {ev_name}")
    lines.append(f"data: {data}")
    return "\n".join(lines) + "\n\n"


async def staff_sse_event_generator(
    *,
    request: Request,
    redis: Redis,
    identity: StreamIdentity,
    last_event_id: int | None = None,
    heartbeat_interval: float = HEARTBEAT_INTERVAL_SECONDS,
    max_events: int | None = None,
    max_heartbeats: int | None = None,
) -> AsyncGenerator[str, None]:
    """Yield SSE frames for missed events, live Redis pub/sub messages, and 20s heartbeats."""
    emitted = 0
    heartbeats = 0
    seen_ids: set[int] = set()

    if last_event_id is not None:
        missed = await _replay_missed_events(
            redis,
            identity=identity,
            last_event_id=last_event_id,
        )
        for env in missed:
            if isinstance(env.get("id"), int):
                seen_ids.add(int(env["id"]))
            yield format_sse_event(env)
            emitted += 1
            if max_events is not None and emitted >= max_events:
                return

    channels = permitted_channels_for_identity(identity)
    pubsub = redis.pubsub()
    await pubsub.subscribe(*channels)
    last_heartbeat = time.monotonic()

    try:
        # Initial retry directive for browser EventSource auto-reconnect
        yield "retry: 3000\n\n"

        while True:
            if await request.is_disconnected():
                break

            poll_timeout = min(0.25, max(0.02, heartbeat_interval / 3.0))
            msg = await pubsub.get_message(ignore_subscribe_messages=True, timeout=poll_timeout)
            now_mono = time.monotonic()

            if msg and msg.get("type") == "message":
                raw_data = msg.get("data")
                if isinstance(raw_data, bytes):
                    raw_data = raw_data.decode("utf-8", errors="replace")
                if isinstance(raw_data, str):
                    try:
                        env = json.loads(raw_data)
                    except json.JSONDecodeError:
                        continue
                    if not isinstance(env, dict):
                        continue
                    if "id" not in env or env["id"] is None:
                        env["id"] = int(await redis.incr(HISTORY_SEQ_KEY))
                        await cast(
                            Awaitable[int],
                            redis.lpush(HISTORY_LIST_KEY, json.dumps(env, default=str)),
                        )
                        await cast(
                            Awaitable[bool],
                            redis.ltrim(HISTORY_LIST_KEY, 0, HISTORY_MAX_ITEMS - 1),
                        )
                    ev_id_int = int(env["id"])
                    if ev_id_int in seen_ids:
                        continue
                    if is_event_permitted(identity, env):
                        seen_ids.add(ev_id_int)
                        yield format_sse_event(env)
                        last_heartbeat = now_mono
                        emitted += 1
                        if max_events is not None and emitted >= max_events:
                            break
                continue

            if now_mono - last_heartbeat >= heartbeat_interval:
                yield f": heartbeat {utc_now().isoformat()}\n\n"
                last_heartbeat = now_mono
                heartbeats += 1
                if max_heartbeats is not None and heartbeats >= max_heartbeats:
                    break

            await asyncio.sleep(0.02)
    finally:
        await pubsub.unsubscribe(*channels)
        await pubsub.aclose()  # type: ignore[no-untyped-call]
