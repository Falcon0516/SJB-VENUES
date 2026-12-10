"""RBAC FastAPI routers for /staff/me and /admin/roles."""

import uuid

from fastapi import APIRouter, Depends, Request
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.redis import get_redis
from app.modules.rbac import service
from app.modules.rbac.deps import StaffContext, get_staff_context, require_permission
from app.modules.rbac.schemas import (
    PermissionRead,
    RoleMatrixResponse,
    RoleWithPermissionsRead,
    StaffMeResponse,
    UpdateRolePermissionsRequest,
)

staff_router = APIRouter(prefix="/staff", tags=["Staff RBAC"])
admin_router = APIRouter(prefix="/admin", tags=["Admin RBAC"])


@staff_router.get("/me", response_model=StaffMeResponse)
async def get_staff_me(
    staff: StaffContext = Depends(get_staff_context),
) -> StaffMeResponse:
    """Return authenticated staff member, roles, effective permissions, and navigation flags."""
    return service.build_staff_me_response(
        staff.user, staff.roles, staff.permissions, staff.assigned_venue_ids
    )


@admin_router.get("/roles", response_model=RoleMatrixResponse)
async def list_roles_matrix(
    _staff: StaffContext = Depends(require_permission(PermissionCode.ROLES_MANAGE)),
    db: AsyncSession = Depends(get_db),
) -> RoleMatrixResponse:
    """Return all roles and the permission matrix (Super Admin)."""
    return await service.get_role_matrix(db)


@admin_router.get("/permissions", response_model=list[PermissionRead])
async def list_permissions(
    _staff: StaffContext = Depends(require_permission(PermissionCode.ROLES_MANAGE)),
    db: AsyncSession = Depends(get_db),
) -> list[PermissionRead]:
    """List canonical permissions."""
    matrix = await service.get_role_matrix(db)
    return matrix.permissions


@admin_router.put("/roles/{role_id}/permissions", response_model=RoleWithPermissionsRead)
async def update_role_permissions(
    role_id: uuid.UUID,
    payload: UpdateRolePermissionsRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.ROLES_MANAGE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> RoleWithPermissionsRead:
    """Replace permissions for a staff role and invalidate RBAC cache immediately."""
    return await service.update_role_permissions(
        db,
        redis,
        actor=staff.user,
        role_id=role_id,
        permission_codes=payload.permissions,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
