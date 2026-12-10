"""Settings API routers: public read and permission-gated admin registry."""

from typing import Any

from fastapi import APIRouter, Depends, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import ErrorCode, PermissionCode
from app.core.errors import AppError
from app.core.redis import get_redis
from app.modules.rbac.deps import StaffContext, get_staff_context, require_any_permission
from app.modules.settings import service
from app.modules.settings.registry import resolve_spec
from app.modules.settings.schemas import SettingRead, SettingUpdateRequest, SettingVersionRead

public_router = APIRouter(prefix="/settings", tags=["Settings"])
admin_router = APIRouter(prefix="/admin/settings", tags=["Admin Settings"])

SETTINGS_READ_PERMISSIONS = (
    PermissionCode.SETTINGS_EDIT,
    PermissionCode.CONFIG_ESCALATION,
    PermissionCode.CONFIG_APPROVAL_WORKFLOWS,
    PermissionCode.CONFIG_CANCELLATION,
    PermissionCode.CONFIG_DEPOSIT,
    PermissionCode.CONFIG_TAX_INVOICE,
    PermissionCode.CONFIG_INTEGRATIONS,
    PermissionCode.CONFIG_AI,
    PermissionCode.CONFIG_FLAGS,
    PermissionCode.CONTACT_EDIT,
    PermissionCode.BRANDING_EDIT,
    PermissionCode.NOTIFICATIONS_EDIT,
)


def _assert_key_write_permission(staff: StaffContext, key: str) -> None:
    spec = resolve_spec(key)
    if not staff.has_permission(spec.write_permission):
        raise AppError(
            ErrorCode.FORBIDDEN,
            f"Missing required permission '{spec.write_permission}' to edit '{key}'.",
            details={"required_permission": spec.write_permission, "key": key},
            status_code=status.HTTP_403_FORBIDDEN,
        )


@public_router.get("/public")
async def get_public_settings(
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    """Return safe public subset of configuration settings for App A & App B bootstrap."""
    return await service.get_public_settings(db, redis)


@admin_router.get("", response_model=list[SettingRead])
async def list_settings(
    _staff: StaffContext = Depends(require_any_permission(*SETTINGS_READ_PERMISSIONS)),
    db: AsyncSession = Depends(get_db),
) -> list[SettingRead]:
    """List all registered settings with metadata and current values."""
    return await service.list_all_settings(db)


@admin_router.get("/{key}", response_model=SettingRead)
async def get_setting(
    key: str,
    _staff: StaffContext = Depends(require_any_permission(*SETTINGS_READ_PERMISSIONS)),
    db: AsyncSession = Depends(get_db),
) -> SettingRead:
    """Get a single setting key with its metadata."""
    return await service.get_setting_detail(db, key)


@admin_router.put("/{key}", response_model=SettingRead)
async def update_setting(
    key: str,
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> SettingRead:
    """Validate, persist, version, audit-log, and cache-invalidate a setting."""
    _assert_key_write_permission(staff, key)
    return await service.update_setting(
        db,
        redis,
        actor=staff.user,
        key=key,
        raw_value=payload.value,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/{key}/versions", response_model=list[SettingVersionRead])
async def list_setting_versions(
    key: str,
    _staff: StaffContext = Depends(require_any_permission(*SETTINGS_READ_PERMISSIONS)),
    db: AsyncSession = Depends(get_db),
) -> list[SettingVersionRead]:
    """List version history for a setting key."""
    return await service.list_versions(db, key)


@admin_router.post("/{key}/restore/{version}", response_model=SettingRead)
async def restore_setting_version(
    key: str,
    version: int,
    request: Request,
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> SettingRead:
    """Restore a setting key to a historical version."""
    _assert_key_write_permission(staff, key)
    return await service.restore_version(
        db,
        redis,
        actor=staff.user,
        key=key,
        version=version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
