"""FastAPI RBAC permission and venue-scope dependencies."""

import uuid
from collections.abc import Callable, Coroutine
from dataclasses import dataclass
from typing import Any

from fastapi import Depends, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import ErrorCode, PermissionCode, UserRoleType
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.rbac import service as rbac_service


@dataclass(slots=True)
class StaffContext:
    user: User
    roles: list[str]
    permissions: frozenset[str]
    assigned_venue_ids: list[uuid.UUID] | None

    def has_permission(self, permission: PermissionCode | str) -> bool:
        return str(permission) in self.permissions

    def assert_venue_access(self, venue_id: uuid.UUID) -> None:
        if self.assigned_venue_ids is not None and venue_id not in self.assigned_venue_ids:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "You do not have access to this venue.",
                details={"venue_id": str(venue_id)},
                status_code=status.HTTP_403_FORBIDDEN,
            )


async def get_staff_context(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> StaffContext:
    if user.role_type != UserRoleType.STAFF.value:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Staff account required.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    roles, permissions, assigned_venue_ids = await rbac_service.get_effective_access(
        db, redis, user.id
    )
    return StaffContext(
        user=user,
        roles=roles,
        permissions=permissions,
        assigned_venue_ids=assigned_venue_ids,
    )


def require_permission(
    permission: PermissionCode | str,
) -> Callable[[StaffContext], Coroutine[Any, Any, StaffContext]]:
    required = str(permission)

    async def _dependency(staff: StaffContext = Depends(get_staff_context)) -> StaffContext:
        if required not in staff.permissions:
            raise AppError(
                ErrorCode.FORBIDDEN,
                f"Missing required permission: {required}.",
                details={"required_permission": required},
                status_code=status.HTTP_403_FORBIDDEN,
            )
        return staff

    return _dependency


def require_any_permission(
    *permissions: PermissionCode | str,
) -> Callable[[StaffContext], Coroutine[Any, Any, StaffContext]]:
    required_set = {str(p) for p in permissions}

    async def _dependency(staff: StaffContext = Depends(get_staff_context)) -> StaffContext:
        if not (staff.permissions & required_set):
            raise AppError(
                ErrorCode.FORBIDDEN,
                "Insufficient permissions for this action.",
                details={"required_any": sorted(required_set)},
                status_code=status.HTTP_403_FORBIDDEN,
            )
        return staff

    return _dependency


def require_venue_access(
    venue_id_param: str = "venue_id",
) -> Callable[..., Coroutine[Any, Any, StaffContext]]:
    """Dependency verifying venue_coordinator scope against a path/query venue_id."""

    async def _dependency(
        venue_id: uuid.UUID,
        staff: StaffContext = Depends(get_staff_context),
    ) -> StaffContext:
        staff.assert_venue_access(venue_id)
        return staff

    # Preserve signature parameter name clarity if needed by callers using `venue_id` path param.
    _ = venue_id_param
    return _dependency
