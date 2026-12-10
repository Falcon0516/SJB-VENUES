"""Audit log admin API router."""

import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Query
from fastapi.responses import Response
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.pagination import CursorPage, PaginationParams
from app.modules.audit import service
from app.modules.audit.schemas import AuditLogRead
from app.modules.rbac.deps import StaffContext, require_permission

router = APIRouter(prefix="/admin/audit", tags=["Audit"])


def _resolve_filters(
    *,
    actor_id: uuid.UUID | None,
    actor: uuid.UUID | None,
    from_dt: datetime | None,
    from_alias: datetime | None,
    to_dt: datetime | None,
    to_alias: datetime | None,
) -> tuple[uuid.UUID | None, datetime | None, datetime | None]:
    return (
        actor_id if actor_id is not None else actor,
        from_dt if from_dt is not None else from_alias,
        to_dt if to_dt is not None else to_alias,
    )


@router.get("", response_model=CursorPage[AuditLogRead])
async def list_audit_events(
    actor_id: uuid.UUID | None = Query(default=None),
    actor: uuid.UUID | None = Query(default=None, description="Alias for actor_id"),
    action: str | None = Query(default=None),
    entity: str | None = Query(default=None),
    entity_id: str | None = Query(default=None),
    from_dt: datetime | None = Query(default=None),
    from_alias: datetime | None = Query(default=None, alias="from", description="Alias for from_dt"),
    to_dt: datetime | None = Query(default=None),
    to_alias: datetime | None = Query(default=None, alias="to", description="Alias for to_dt"),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.AUDIT_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[AuditLogRead]:
    """Query append-only audit log entries with filters and cursor pagination."""
    resolved_actor, resolved_from, resolved_to = _resolve_filters(
        actor_id=actor_id,
        actor=actor,
        from_dt=from_dt,
        from_alias=from_alias,
        to_dt=to_dt,
        to_alias=to_alias,
    )
    return await service.list_audit_logs(
        db,
        actor_id=resolved_actor,
        action=action,
        entity=entity,
        entity_id=entity_id,
        from_dt=resolved_from,
        to_dt=resolved_to,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@router.get("/export")
async def export_audit_events(
    actor_id: uuid.UUID | None = Query(default=None),
    actor: uuid.UUID | None = Query(default=None, description="Alias for actor_id"),
    action: str | None = Query(default=None),
    entity: str | None = Query(default=None),
    entity_id: str | None = Query(default=None),
    from_dt: datetime | None = Query(default=None),
    from_alias: datetime | None = Query(default=None, alias="from", description="Alias for from_dt"),
    to_dt: datetime | None = Query(default=None),
    to_alias: datetime | None = Query(default=None, alias="to", description="Alias for to_dt"),
    limit: int = Query(default=5000, ge=1, le=20000),
    _staff: StaffContext = Depends(require_permission(PermissionCode.AUDIT_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> Response:
    """Export filtered audit log entries as UTF-8 CSV."""
    resolved_actor, resolved_from, resolved_to = _resolve_filters(
        actor_id=actor_id,
        actor=actor,
        from_dt=from_dt,
        from_alias=from_alias,
        to_dt=to_dt,
        to_alias=to_alias,
    )
    csv_body = await service.export_audit_logs_csv(
        db,
        actor_id=resolved_actor,
        action=action,
        entity=entity,
        entity_id=entity_id,
        from_dt=resolved_from,
        to_dt=resolved_to,
        limit=limit,
    )
    return Response(
        content=csv_body.encode("utf-8"),
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="audit-logs.csv"'},
    )
