"""Database queries for RBAC roles, permissions, and user role/venue assignments."""

import uuid

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.models.rbac import (
    Permission,
    RolePermission,
    StaffRole,
    UserRole,
    UserVenueAssignment,
)


async def get_user_role_names(db: AsyncSession, user_id: uuid.UUID) -> list[str]:
    stmt = (
        select(StaffRole.name)
        .join(UserRole, UserRole.role_id == StaffRole.id)
        .where(UserRole.user_id == user_id)
        .order_by(StaffRole.name.asc())
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def get_user_effective_permissions(db: AsyncSession, user_id: uuid.UUID) -> list[str]:
    stmt = (
        select(Permission.code)
        .distinct()
        .join(RolePermission, RolePermission.permission_id == Permission.id)
        .join(UserRole, UserRole.role_id == RolePermission.role_id)
        .where(UserRole.user_id == user_id)
        .order_by(Permission.code.asc())
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def get_user_assigned_venue_ids(db: AsyncSession, user_id: uuid.UUID) -> list[uuid.UUID]:
    stmt = select(UserVenueAssignment.venue_id).where(UserVenueAssignment.user_id == user_id)
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def list_roles(db: AsyncSession) -> list[StaffRole]:
    res = await db.execute(select(StaffRole).order_by(StaffRole.name.asc()))
    return list(res.scalars().all())


async def get_role_by_id(db: AsyncSession, role_id: uuid.UUID) -> StaffRole | None:
    res = await db.execute(select(StaffRole).where(StaffRole.id == role_id))
    return res.scalar_one_or_none()


async def list_permissions(db: AsyncSession) -> list[Permission]:
    res = await db.execute(select(Permission).order_by(Permission.code.asc()))
    return list(res.scalars().all())


async def get_role_permission_codes(db: AsyncSession, role_id: uuid.UUID) -> list[str]:
    stmt = (
        select(Permission.code)
        .join(RolePermission, RolePermission.permission_id == Permission.id)
        .where(RolePermission.role_id == role_id)
        .order_by(Permission.code.asc())
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def replace_role_permissions(
    db: AsyncSession, role_id: uuid.UUID, permission_ids: list[uuid.UUID]
) -> None:
    await db.execute(delete(RolePermission).where(RolePermission.role_id == role_id))
    for perm_id in permission_ids:
        db.add(RolePermission(role_id=role_id, permission_id=perm_id))
    await db.flush()
