"""RBAC service with versioned Redis cache and immediate invalidation."""

import json
import uuid

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, PermissionCode, StaffRoleName
from app.core.errors import AppError
from app.core.models.auth import User
from app.modules.audit import service as audit_service
from app.modules.rbac import repository
from app.modules.rbac.schemas import (
    PermissionRead,
    RoleMatrixResponse,
    RoleWithPermissionsRead,
    StaffMeResponse,
    StaffProfileSummary,
)

RBAC_CACHE_VERSION_KEY = "rbac:matrix_version"
RBAC_USER_CACHE_TTL = 300

UNRESTRICTED_VENUE_ROLES: frozenset[str] = frozenset(
    {
        StaffRoleName.SUPER_ADMIN.value,
        StaffRoleName.ADMINISTRATION.value,
        StaffRoleName.PRINCIPAL.value,
        StaffRoleName.FINANCE.value,
    }
)


async def _get_cache_version(redis: Redis) -> str:
    ver = await redis.get(RBAC_CACHE_VERSION_KEY)
    if ver is None:
        await redis.set(RBAC_CACHE_VERSION_KEY, "1")
        return "1"
    return str(ver)


async def invalidate_rbac_cache(redis: Redis) -> None:
    await redis.incr(RBAC_CACHE_VERSION_KEY)


async def get_effective_access(
    db: AsyncSession,
    redis: Redis,
    user_id: uuid.UUID,
) -> tuple[list[str], frozenset[str], list[uuid.UUID] | None]:
    """Return (role_names, permissions_set, assigned_venue_ids_or_none)."""
    ver = await _get_cache_version(redis)
    cache_key = f"rbac:v{ver}:user:{user_id}"
    cached = await redis.get(cache_key)
    if cached is not None:
        data = json.loads(cached)
        venue_ids = (
            [uuid.UUID(v) for v in data["assigned_venue_ids"]]
            if data["assigned_venue_ids"] is not None
            else None
        )
        return list(data["roles"]), frozenset(data["permissions"]), venue_ids

    roles = await repository.get_user_role_names(db, user_id)
    perms = await repository.get_user_effective_permissions(db, user_id)

    has_unrestricted = any(r in UNRESTRICTED_VENUE_ROLES for r in roles)
    assigned_venue_ids: list[uuid.UUID] | None = None
    if not has_unrestricted and StaffRoleName.VENUE_COORDINATOR.value in roles:
        assigned_venue_ids = await repository.get_user_assigned_venue_ids(db, user_id)

    await redis.set(
        cache_key,
        json.dumps(
            {
                "roles": roles,
                "permissions": perms,
                "assigned_venue_ids": (
                    [str(v) for v in assigned_venue_ids]
                    if assigned_venue_ids is not None
                    else None
                ),
            }
        ),
        ex=RBAC_USER_CACHE_TTL,
    )
    return roles, frozenset(perms), assigned_venue_ids


def build_navigation_entitlements(permissions: frozenset[str]) -> dict[str, bool]:
    has_any_config = any(p.startswith("config.") for p in permissions)
    return {
        "dashboard": bool(permissions),
        "requests": PermissionCode.BOOKINGS_VIEW.value in permissions,
        "calendar": (
            PermissionCode.BOOKINGS_VIEW.value in permissions
            or PermissionCode.BOOKINGS_INTERNAL_CREATE.value in permissions
        ),
        "priority_reservations": PermissionCode.PRIORITY_RESERVE.value in permissions,
        "venues": PermissionCode.VENUES_VIEW.value in permissions,
        "catalog": PermissionCode.CATALOG_EDIT.value in permissions,
        "pricing": PermissionCode.PRICING_EDIT.value in permissions,
        "payments": PermissionCode.PAYMENTS_VIEW.value in permissions,
        "deposits": PermissionCode.DEPOSITS_RELEASE.value in permissions,
        "invoices": PermissionCode.INVOICES_VIEW.value in permissions,
        "users": PermissionCode.USERS_VIEW.value in permissions,
        "reports": PermissionCode.REPORTS_VIEW.value in permissions,
        "executive_reports": PermissionCode.REPORTS_EXECUTIVE.value in permissions,
        "content": PermissionCode.CONTENT_EDIT.value in permissions,
        "forms": PermissionCode.FORMS_EDIT.value in permissions,
        "notifications": PermissionCode.NOTIFICATIONS_EDIT.value in permissions,
        "contact": PermissionCode.CONTACT_EDIT.value in permissions,
        "branding": PermissionCode.BRANDING_EDIT.value in permissions,
        "roles": PermissionCode.ROLES_MANAGE.value in permissions,
        "audit": PermissionCode.AUDIT_VIEW.value in permissions,
        "settings": (
            PermissionCode.SETTINGS_EDIT.value in permissions or has_any_config
        ),
        "super_admin_panel": has_any_config or PermissionCode.ROLES_MANAGE.value in permissions,
    }


def build_staff_me_response(
    user: User,
    roles: list[str],
    permissions: frozenset[str],
    assigned_venue_ids: list[uuid.UUID] | None,
) -> StaffMeResponse:
    sorted_perms = sorted(permissions)
    return StaffMeResponse(
        user=StaffProfileSummary(
            id=user.id,
            name=user.name,
            email=user.email,
            phone=user.phone,
            role_type=user.role_type,
            is_verified=user.is_verified,
            locale=user.locale,
        ),
        roles=roles,
        permissions=sorted_perms,
        assigned_venue_ids=assigned_venue_ids,
        navigation=build_navigation_entitlements(permissions),
    )


async def get_role_matrix(db: AsyncSession) -> RoleMatrixResponse:
    roles = await repository.list_roles(db)
    perms = await repository.list_permissions(db)
    role_reads: list[RoleWithPermissionsRead] = []
    for role in roles:
        role_perms = await repository.get_role_permission_codes(db, role.id)
        role_reads.append(
            RoleWithPermissionsRead(
                id=role.id,
                name=role.name,
                display_name=role.display_name,
                description=role.description,
                is_system=role.is_system,
                permissions=role_perms,
                created_at=role.created_at,
                updated_at=role.updated_at,
            )
        )
    return RoleMatrixResponse(
        roles=role_reads,
        permissions=[PermissionRead.model_validate(p) for p in perms],
    )


async def update_role_permissions(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    role_id: uuid.UUID,
    permission_codes: list[str],
    ip: str | None = None,
    request_id: str | None = None,
) -> RoleWithPermissionsRead:
    role = await repository.get_role_by_id(db, role_id)
    if role is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Role not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )

    all_perms = await repository.list_permissions(db)
    perm_by_code = {p.code: p for p in all_perms}
    unique_codes = sorted(set(permission_codes))
    unknown = [c for c in unique_codes if c not in perm_by_code]
    if unknown:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "One or more permission codes are invalid.",
            details={"unknown_permissions": unknown},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    if (
        role.name == StaffRoleName.SUPER_ADMIN.value
        and PermissionCode.ROLES_MANAGE.value not in unique_codes
    ):
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "super_admin must retain roles.manage permission.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    before_codes = await repository.get_role_permission_codes(db, role.id)
    await repository.replace_role_permissions(
        db, role.id, [perm_by_code[c].id for c in unique_codes]
    )
    await audit_service.log(
        db,
        actor,
        "rbac.role_permissions.update",
        "staff_role",
        role.id,
        before={"role": role.name, "permissions": before_codes},
        after={"role": role.name, "permissions": unique_codes},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_rbac_cache(redis)

    return RoleWithPermissionsRead(
        id=role.id,
        name=role.name,
        display_name=role.display_name,
        description=role.description,
        is_system=role.is_system,
        permissions=unique_codes,
        created_at=role.created_at,
        updated_at=role.updated_at,
    )
