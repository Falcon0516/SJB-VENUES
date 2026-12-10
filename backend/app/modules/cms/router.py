"""CMS and Branding API routers."""

from typing import Any

from fastapi import APIRouter, Depends, Query, Request
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import Locale, PermissionCode
from app.core.publishing import PublishReceipt
from app.core.redis import get_redis
from app.modules.cms import service
from app.modules.cms.schemas import (
    CmsBlockAdminSummary,
    CmsBlockDraftUpdate,
    CmsBlockPreviewResponse,
    CmsBlockPublicRead,
    CmsPublishRequest,
    CmsVersionItem,
)
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import BrandingConfig, SettingUpdateRequest

public_router = APIRouter(tags=["CMS"])
admin_router = APIRouter(prefix="/admin", tags=["Admin CMS & Branding"])


@public_router.get("/content/{key}", response_model=CmsBlockPublicRead)
async def get_public_cms_block(
    key: str,
    locale: str = Query(default=Locale.EN.value),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CmsBlockPublicRead:
    return await service.get_public_content(db, redis, key, locale=locale)


@admin_router.get("/cms", response_model=list[CmsBlockAdminSummary])
async def admin_list_cms_blocks(
    locale: str = Query(default=Locale.EN.value),
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[CmsBlockAdminSummary]:
    return await service.list_admin_cms_keys(db, locale=locale)


@admin_router.get("/cms/{key}", response_model=CmsBlockPreviewResponse)
@admin_router.get("/cms/{key}/preview", response_model=CmsBlockPreviewResponse)
async def admin_get_or_preview_cms(
    key: str,
    locale: str = Query(default=Locale.EN.value),
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CmsBlockPreviewResponse:
    return await service.get_admin_cms_preview(db, redis, key, locale=locale)


@admin_router.put("/cms/{key}/draft", response_model=CmsBlockPreviewResponse)
async def admin_save_cms_draft(
    key: str,
    payload: CmsBlockDraftUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CmsBlockPreviewResponse:
    return await service.save_cms_draft(
        db,
        redis,
        actor=staff.user,
        key=key,
        content=payload.content,
        locale=payload.locale,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/cms/{key}/publish", response_model=PublishReceipt)
async def admin_publish_cms(
    key: str,
    payload: CmsPublishRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.publish_cms_block(
        db,
        redis,
        actor=staff.user,
        key=key,
        confirmation_token=payload.confirmation_token,
        change_note=payload.change_note,
        locale=payload.locale,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/cms/{key}/versions", response_model=list[CmsVersionItem])
async def admin_list_cms_versions(
    key: str,
    locale: str = Query(default=Locale.EN.value),
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[CmsVersionItem]:
    return await service.list_cms_versions(db, key, locale=locale)


@admin_router.post("/cms/{key}/versions/{version}/restore", response_model=PublishReceipt)
async def admin_restore_cms_version(
    key: str,
    version: int,
    request: Request,
    locale: str = Query(default=Locale.EN.value),
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.restore_cms_version(
        db,
        redis,
        actor=staff.user,
        key=key,
        version=version,
        locale=locale,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/branding")
async def admin_get_branding(
    _staff: StaffContext = Depends(require_permission(PermissionCode.BRANDING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    val = await settings_service.get_setting_value(db, redis, "branding")
    return dict(BrandingConfig.model_validate(val).model_dump(mode="json"))


@admin_router.put("/branding")
async def admin_update_branding(
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BRANDING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    updated = await settings_service.update_setting(
        db,
        redis,
        actor=staff.user,
        key="branding",
        raw_value=payload.value,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return dict(updated.value)
