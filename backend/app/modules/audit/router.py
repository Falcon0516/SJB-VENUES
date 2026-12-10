"""Audit log admin API router."""

import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.pagination import CursorPage, PaginationParams
from app.modules.audit import service
from app.modules.audit.schemas import AuditLogRead
from app.modules.rbac.deps import StaffContext, require_permission

router = APIRouter(prefix="/admin/audit", tags=["Audit"])


@router.get("", response_model=CursorPage[AuditLogRead])
async def list_audit_events(
    actor_id: uuid.UUID | None = Query(default=None),
    action: str | None = Query(default=None),
    entity: str | None = Query(default=None),
    entity_id: str | None = Query(default=None),
    from_dt: datetime | None = Query(default=None),
    to_dt: datetime | None = Query(default=None),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.AUDIT_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[AuditLogRead]:
    """Query append-only audit log entries with filters and cursor pagination."""
    return await service.list_audit_logs(
        db,
        actor_id=actor_id,
        action=action,
        entity=entity,
        entity_id=entity_id,
        from_dt=from_dt,
        to_dt=to_dt,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )
