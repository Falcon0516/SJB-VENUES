"""Contact, meeting slots, callback requests, and blackout dates API routers."""

import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.models.auth import User
from app.core.rate_limit import rate_limit_ip
from app.core.redis import get_redis
from app.modules.auth.deps import get_optional_user
from app.modules.contact import service
from app.modules.contact.schemas import (
    BlackoutCreateRequest,
    BlackoutRead,
    CallbackRequestCreate,
    CallbackRequestRead,
    CallbackRequestUpdate,
    MeetingSlotCreate,
    MeetingSlotRead,
    MeetingSlotUpdate,
    PublicContactResponse,
)
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import ContactAdminConfig, SettingUpdateRequest

public_router = APIRouter(prefix="/contact", tags=["Contact"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Contact & Blackouts"])


@public_router.get("", response_model=PublicContactResponse)
async def get_contact_info(
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublicContactResponse:
    return await service.get_public_contact(db, redis)


@public_router.post(
    "/callback-request",
    response_model=CallbackRequestRead,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(rate_limit_ip("callback_req", capacity=20, refill_per_second=0.2))],
)
async def create_callback_request(
    payload: CallbackRequestCreate,
    user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CallbackRequestRead:
    return await service.submit_callback_request(db, redis, user=user, payload=payload)


@admin_router.get("/contact")
async def admin_get_contact(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    val = await settings_service.get_setting_value(db, redis, "contact.admin")
    return dict(ContactAdminConfig.model_validate(val).model_dump(mode="json"))


@admin_router.put("/contact")
async def admin_update_contact(
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    updated = await settings_service.update_setting(
        db,
        redis,
        actor=staff.user,
        key="contact.admin",
        raw_value=payload.value,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return dict(updated.value)


@admin_router.get("/meeting-slots", response_model=list[MeetingSlotRead])
async def admin_list_meeting_slots(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[MeetingSlotRead]:
    return await service.list_meeting_slots(db)


@admin_router.post(
    "/meeting-slots", response_model=MeetingSlotRead, status_code=status.HTTP_201_CREATED
)
async def admin_create_meeting_slot(
    payload: MeetingSlotCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> MeetingSlotRead:
    return await service.create_meeting_slot(
        db,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.patch("/meeting-slots/{slot_id}", response_model=MeetingSlotRead)
async def admin_update_meeting_slot(
    slot_id: uuid.UUID,
    payload: MeetingSlotUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> MeetingSlotRead:
    return await service.update_meeting_slot(
        db,
        actor=staff.user,
        slot_id=slot_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/meeting-slots/{slot_id}")
async def admin_delete_meeting_slot(
    slot_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    return await service.delete_meeting_slot(
        db,
        actor=staff.user,
        slot_id=slot_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/callback-requests", response_model=list[CallbackRequestRead])
async def admin_list_callback_requests(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[CallbackRequestRead]:
    return await service.list_callback_requests(db)


@admin_router.patch("/callback-requests/{req_id}", response_model=CallbackRequestRead)
async def admin_update_callback_request(
    req_id: uuid.UUID,
    payload: CallbackRequestUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTACT_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> CallbackRequestRead:
    return await service.update_callback_request(
        db,
        actor=staff.user,
        req_id=req_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/blackouts", response_model=list[BlackoutRead])
async def admin_list_blackouts(
    venue_id: uuid.UUID | None = Query(default=None),
    _staff: StaffContext = Depends(require_permission(PermissionCode.SETTINGS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[BlackoutRead]:
    return await service.list_blackouts(db, venue_id=venue_id)


@admin_router.post(
    "/blackouts", response_model=list[BlackoutRead], status_code=status.HTTP_201_CREATED
)
async def admin_create_blackout(
    payload: BlackoutCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.SETTINGS_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[BlackoutRead]:
    return await service.create_blackout(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/blackouts/{block_id}")
async def admin_delete_blackout(
    block_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.SETTINGS_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    return await service.delete_blackout(
        db,
        redis,
        actor=staff.user,
        block_id=block_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
