"""Forms API routers: public published schemas and admin draft/preview/publish/versioning."""

from fastapi import APIRouter, Depends, Request
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import FormKey, PermissionCode
from app.core.publishing import PublishReceipt
from app.core.redis import get_redis
from app.modules.forms import service
from app.modules.forms.schemas import (
    FormDefinitionRead,
    FormDraftRequest,
    FormPreviewResponse,
    FormPublishRequest,
    FormVersionItem,
)
from app.modules.rbac.deps import StaffContext, require_permission

public_router = APIRouter(prefix="/forms", tags=["Forms"])
admin_router = APIRouter(prefix="/admin/forms", tags=["Admin Forms"])


@public_router.get("/customiser", response_model=FormDefinitionRead)
async def get_public_customiser_form(
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> FormDefinitionRead:
    return await service.get_public_form(db, redis, FormKey.CUSTOMISER)


@public_router.get("/profile", response_model=FormDefinitionRead)
async def get_public_profile_form(
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> FormDefinitionRead:
    return await service.get_public_form(db, redis, FormKey.PROFILE)


@admin_router.get("/{key}", response_model=FormPreviewResponse)
@admin_router.get("/{key}/preview", response_model=FormPreviewResponse)
async def admin_get_or_preview_form(
    key: FormKey,
    _staff: StaffContext = Depends(require_permission(PermissionCode.FORMS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> FormPreviewResponse:
    return await service.get_admin_form_preview(db, key)


@admin_router.put("/{key}/draft", response_model=FormPreviewResponse)
async def admin_save_form_draft(
    key: FormKey,
    payload: FormDraftRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.FORMS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> FormPreviewResponse:
    return await service.save_form_draft(
        db,
        actor=staff.user,
        key=key,
        schema_doc=payload.schema_doc,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/{key}/publish", response_model=PublishReceipt)
async def admin_publish_form(
    key: FormKey,
    payload: FormPublishRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.FORMS_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.publish_form(
        db,
        redis,
        actor=staff.user,
        key=key,
        confirmation_token=payload.confirmation_token,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/{key}/versions", response_model=list[FormVersionItem])
async def admin_list_form_versions(
    key: FormKey,
    _staff: StaffContext = Depends(require_permission(PermissionCode.FORMS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[FormVersionItem]:
    return await service.list_form_versions(db, key)


@admin_router.post("/{key}/versions/{version}/restore", response_model=PublishReceipt)
async def admin_restore_form_version(
    key: FormKey,
    version: int,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.FORMS_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.restore_form_version(
        db,
        redis,
        actor=staff.user,
        key=key,
        version=version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
