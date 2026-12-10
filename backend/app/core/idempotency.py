"""Redis-backed Idempotency-Key guard with request payload hash verification."""

import hashlib
import json
from dataclasses import dataclass
from typing import Any

from fastapi import status
from redis.asyncio import Redis

from app.core.enums import ErrorCode
from app.core.errors import AppError

IDEMPOTENCY_TTL_SECONDS = 24 * 60 * 60
INFLIGHT_LOCK_TTL_SECONDS = 30


@dataclass(slots=True)
class IdempotencyRecord:
    request_hash: str
    status_code: int
    response_body: Any


def compute_request_hash(
    method: str,
    path: str,
    actor_scope: str,
    payload: Any,
) -> str:
    canonical = json.dumps(
        {
            "method": method.upper(),
            "path": path,
            "actor": actor_scope,
            "payload": payload,
        },
        sort_keys=True,
        separators=(",", ":"),
        default=str,
    )
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


class IdempotencyStore:
    """Manage idempotency records in Redis keyed by actor + route + Idempotency-Key."""

    def __init__(self, redis: Redis) -> None:
        self.redis = redis

    @staticmethod
    def _record_key(actor_scope: str, path: str, key: str) -> str:
        return f"idem:rec:{actor_scope}:{path}:{key}"

    @staticmethod
    def _lock_key(actor_scope: str, path: str, key: str) -> str:
        return f"idem:lock:{actor_scope}:{path}:{key}"

    async def lookup(
        self,
        *,
        actor_scope: str,
        path: str,
        key: str,
        request_hash: str,
    ) -> IdempotencyRecord | None:
        raw = await self.redis.get(self._record_key(actor_scope, path, key))
        if raw is None:
            return None
        data = json.loads(raw)
        if data["request_hash"] != request_hash:
            raise AppError(
                ErrorCode.IDEMPOTENCY_CONFLICT,
                "Idempotency-Key was already used with a different request payload.",
                status_code=status.HTTP_409_CONFLICT,
            )
        return IdempotencyRecord(
            request_hash=data["request_hash"],
            status_code=int(data["status_code"]),
            response_body=data["response_body"],
        )

    async def acquire_lock(self, *, actor_scope: str, path: str, key: str) -> bool:
        acquired = await self.redis.set(
            self._lock_key(actor_scope, path, key),
            "1",
            ex=INFLIGHT_LOCK_TTL_SECONDS,
            nx=True,
        )
        return bool(acquired)

    async def release_lock(self, *, actor_scope: str, path: str, key: str) -> None:
        await self.redis.delete(self._lock_key(actor_scope, path, key))

    async def store(
        self,
        *,
        actor_scope: str,
        path: str,
        key: str,
        request_hash: str,
        status_code: int,
        response_body: Any,
        ttl_seconds: int = IDEMPOTENCY_TTL_SECONDS,
    ) -> None:
        payload = json.dumps(
            {
                "request_hash": request_hash,
                "status_code": status_code,
                "response_body": response_body,
            },
            default=str,
        )
        await self.redis.set(
            self._record_key(actor_scope, path, key),
            payload,
            ex=ttl_seconds,
        )
