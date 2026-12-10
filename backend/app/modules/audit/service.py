"""Audit log service with automatic sensitive-field redaction and cursor pagination."""

import csv
import io
import json
import uuid
from datetime import datetime
from typing import Any

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.logging import redact_sensitive
from app.core.models.auth import User
from app.core.models.system import AuditLog
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit import repository
from app.modules.audit.schemas import AuditFieldDiff, AuditLogRead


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


def compute_audit_diff(
    before: dict[str, Any] | None,
    after: dict[str, Any] | None,
) -> list[AuditFieldDiff]:
    """Compute a deterministic field-level diff between redacted before/after snapshots."""
    if before is None and after is None:
        return []
    from app.core.publishing import compute_diff

    raw_diffs = compute_diff(before, after or {})
    return [
        AuditFieldDiff(
            field=item.field,
            change_type=item.change_type,
            before=item.before,
            after=item.after,
        )
        for item in raw_diffs
    ]


def format_audit_summary(row: AuditLog, diff: list[AuditFieldDiff]) -> str:
    """Build a concise human-readable description for an audit log row."""
    actor_label = row.actor_role or ("actor" if row.actor_id else "system")
    action_label = row.action.replace(".", " ").replace("_", " ")
    target = f"{row.entity} ({row.entity_id})" if row.entity_id else row.entity
    if not diff:
        return f"{actor_label} {action_label} {target}"
    preview_fields = ", ".join(item.field for item in diff[:5])
    if len(diff) > 5:
        preview_fields = f"{preview_fields} (+{len(diff) - 5} more)"
    return f"{actor_label} {action_label} {target} [{preview_fields}]"


def serialize_audit_log(row: AuditLog) -> AuditLogRead:
    """Convert an AuditLog ORM instance into AuditLogRead with computed diff and summary."""
    diff = compute_audit_diff(row.before, row.after)
    return AuditLogRead(
        id=row.id,
        actor_id=row.actor_id,
        actor_role=row.actor_role,
        action=row.action,
        entity=row.entity,
        entity_id=row.entity_id,
        before=row.before,
        after=row.after,
        diff=diff,
        summary=format_audit_summary(row, diff),
        ip=row.ip,
        request_id=row.request_id,
        created_at=row.created_at,
    )


def _csv_safe(value: Any) -> str:
    text = "" if value is None else str(value)
    if text and text[0] in ("=", "+", "-", "@", "\t", "\r"):
        return "'" + text
    return text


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
        items=[serialize_audit_log(row) for row in page_rows],
        next_cursor=next_cursor,
    )


async def export_audit_logs_csv(
    db: AsyncSession,
    *,
    actor_id: uuid.UUID | None = None,
    action: str | None = None,
    entity: str | None = None,
    entity_id: str | None = None,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    limit: int = 5000,
) -> str:
    """Export filtered audit logs as an Excel-safe UTF-8 CSV string."""
    rows = await repository.query_audit_logs(
        db,
        actor_id=actor_id,
        action=action,
        entity=entity,
        entity_id=entity_id,
        from_dt=from_dt,
        to_dt=to_dt,
        limit=limit,
    )
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "id",
            "created_at",
            "actor_id",
            "actor_role",
            "action",
            "entity",
            "entity_id",
            "summary",
            "diff",
            "before",
            "after",
            "ip",
            "request_id",
        ]
    )
    for row in rows[:limit]:
        entry = serialize_audit_log(row)
        writer.writerow(
            [
                str(entry.id),
                entry.created_at.isoformat(),
                str(entry.actor_id) if entry.actor_id else "",
                _csv_safe(entry.actor_role),
                _csv_safe(entry.action),
                _csv_safe(entry.entity),
                _csv_safe(entry.entity_id),
                _csv_safe(entry.summary),
                _csv_safe(
                    json.dumps(
                        [item.model_dump(mode="json") for item in entry.diff],
                        separators=(",", ":"),
                        default=str,
                    )
                ),
                _csv_safe(
                    json.dumps(entry.before, separators=(",", ":"), default=str)
                    if entry.before is not None
                    else ""
                ),
                _csv_safe(
                    json.dumps(entry.after, separators=(",", ":"), default=str)
                    if entry.after is not None
                    else ""
                ),
                _csv_safe(entry.ip),
                _csv_safe(entry.request_id),
            ]
        )
    return buf.getvalue()
