"""Audit log service with automatic sensitive-field redaction and cursor pagination."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.logging import redact_sensitive
from app.core.models.auth import User
from app.core.models.system import AuditLog
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit import repository
from app.modules.audit.schemas import AuditLogRead


def _sanitize_snapshot(data: dict[str, Any] | None) -> dict[str, Any] | None:
    if data is None:
        return None
    sanitized = redact_sensitive(data)
    return dict(sanitized) if isinstance(sanitized, dict) else {"value": sanitized}


async def log_event(
    db: AsyncSession,
    actor: User | uuid.UUID | None,
    action: str,
    entity: str,
    entity_id: str | uuid.UUID | None = None,
    before: dict[str, Any] | None = None,
    after: dict[str, Any] | None = None,
    ip: str | None = None,
    *,
    actor_role: str | None = None,
    request_id: str | None = None,
) -> AuditLog:
    """Append an immutable row to audit_log inside the active transaction."""
    if isinstance(actor, User):
        actor_id: uuid.UUID | None = actor.id
        resolved_role: str | None = actor_role or actor.role_type
    else:
        actor_id = actor
        resolved_role = actor_role

    return await repository.insert_audit_log(
        db,
        actor_id=actor_id,
        actor_role=resolved_role,
        action=action,
        entity=entity,
        entity_id=str(entity_id) if entity_id is not None else None,
        before=_sanitize_snapshot(before),
        after=_sanitize_snapshot(after),
        ip=ip,
        request_id=request_id,
    )


# Alias matching blueprint/prompt call style: `await audit.log(db, actor, ...)`
log = log_event


async def list_audit_logs(
    db: AsyncSession,
    *,
    actor_id: uuid.UUID | None = None,
    action: str | None = None,
    entity: str | None = None,
    entity_id: str | None = None,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[AuditLogRead]:
    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.query_audit_logs(
        db,
        actor_id=actor_id,
        action=action,
        entity=entity,
        entity_id=entity_id,
        from_dt=from_dt,
        to_dt=to_dt,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last = page_rows[-1]
        next_cursor = encode_cursor(
            {"created_at": last.created_at.isoformat(), "id": str(last.id)}
        )

    return CursorPage[AuditLogRead](
        items=[AuditLogRead.model_validate(row) for row in page_rows],
        next_cursor=next_cursor,
    )
