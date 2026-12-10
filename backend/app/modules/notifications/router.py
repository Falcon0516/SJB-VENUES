"""FastAPI routers for renter/staff notifications, preferences, devices, and template editor."""

import uuid
from pathlib import Path

from fastapi import APIRouter, Depends, Query, Request, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.database import get_db
from app.core.enums import ErrorCode, PermissionCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.pagination import CursorPage, PaginationParams
from app.modules.auth.deps import get_current_user
from app.modules.notifications import service
from app.modules.notifications.schemas import (
    DeviceRead,
    DeviceRegisterRequest,
    NotificationLogRead,
    NotificationPreferencesPayload,
    NotificationTemplateListResponse,
    NotificationTemplatePreviewRequest,
    NotificationTemplatePreviewResponse,
    NotificationTemplateRead,
    NotificationTemplateTestSendRequest,
    NotificationTemplateUpdateRequest,
    NotificationTestSendResponse,
    NotificationUnreadCountResponse,
)
from app.modules.rbac.deps import StaffContext, get_staff_context, require_permission

me_router = APIRouter(prefix="/me", tags=["Notifications"])
staff_router = APIRouter(prefix="/staff/notifications", tags=["Staff Notifications"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Notifications"])
public_assets_router = APIRouter(prefix="/notifications/assets", tags=["Notification Assets"])

ALLOWED_EMAIL_ASSETS = {
    "header_navy.webp",
    "header_navy@card.webp",
    "footer_ivory.webp",
    "footer_ivory@card.webp",
}
EMAIL_ASSETS_DIR = Path(__file__).resolve().parents[2] / "templates" / "email" / "assets"


@public_assets_router.get("/{filename}")
async def get_email_asset(filename: str) -> Response:
    """Serve static brand email header/footer WebP artwork."""
    if filename not in ALLOWED_EMAIL_ASSETS:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Notification asset not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    data = (EMAIL_ASSETS_DIR / filename).read_bytes()
    return Response(
        content=data,
        media_type="image/webp",
        headers={"Cache-Control": "public, max-age=86400"},
    )


@me_router.get("/notifications", response_model=CursorPage[NotificationLogRead])
async def list_my_notifications(
    unread_only: bool = Query(default=False),
    pagination: PaginationParams = Depends(),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[NotificationLogRead]:
    """List authenticated user's in-app notifications."""
    return await service.list_my_notifications(
        db,
        user_id=user.id,
        unread_only=unread_only,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@me_router.get("/notifications/unread-count", response_model=NotificationUnreadCountResponse)
async def get_my_unread_count(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> NotificationUnreadCountResponse:
    count = await service.get_unread_count(db, user_id=user.id)
    return NotificationUnreadCountResponse(unread_count=count)


@me_router.post("/notifications/{notification_id}/read", response_model=NotificationLogRead)
async def mark_my_notification_read(
    notification_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> NotificationLogRead:
    return await service.mark_notification_read(
        db, notification_id=notification_id, user_id=user.id
    )


@me_router.post("/notifications/read-all")
async def mark_all_my_notifications_read(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, int]:
    updated = await service.mark_all_read(db, user_id=user.id)
    return {"marked_read": updated}


@me_router.get("/notification-preferences", response_model=NotificationPreferencesPayload)
async def get_my_notification_preferences(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> NotificationPreferencesPayload:
    return await service.get_preferences(db, user_id=user.id)


@me_router.put("/notification-preferences", response_model=NotificationPreferencesPayload)
async def update_my_notification_preferences(
    payload: NotificationPreferencesPayload,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> NotificationPreferencesPayload:
    return await service.update_preferences(db, user_id=user.id, payload=payload)


@me_router.post("/devices", response_model=list[DeviceRead])
async def register_device_token(
    payload: DeviceRegisterRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[DeviceRead]:
    """Register an FCM device token for push notifications."""
    return await service.register_device(db, user_id=user.id, payload=payload)


@me_router.delete("/devices/{token}", status_code=status.HTTP_204_NO_CONTENT)
async def unregister_device_token(
    token: str,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.unregister_device(db, user_id=user.id, token=token)


@staff_router.get("", response_model=CursorPage[NotificationLogRead])
async def list_staff_notifications(
    unread_only: bool = Query(default=False),
    pagination: PaginationParams = Depends(),
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[NotificationLogRead]:
    return await service.list_my_notifications(
        db,
        user_id=staff.user.id,
        unread_only=unread_only,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@staff_router.get("/unread-count", response_model=NotificationUnreadCountResponse)
async def get_staff_unread_count(
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
) -> NotificationUnreadCountResponse:
    count = await service.get_unread_count(db, user_id=staff.user.id)
    return NotificationUnreadCountResponse(unread_count=count)


@staff_router.post("/{notification_id}/read", response_model=NotificationLogRead)
async def mark_staff_notification_read(
    notification_id: uuid.UUID,
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
) -> NotificationLogRead:
    return await service.mark_notification_read(
        db, notification_id=notification_id, user_id=staff.user.id
    )


@staff_router.post("/read-all")
async def mark_all_staff_notifications_read(
    staff: StaffContext = Depends(get_staff_context),
    db: AsyncSession = Depends(get_db),
) -> dict[str, int]:
    updated = await service.mark_all_read(db, user_id=staff.user.id)
    return {"marked_read": updated}


@admin_router.get("/notification-templates", response_model=NotificationTemplateListResponse)
async def list_notification_templates(
    event: str | None = Query(default=None),
    channel: str | None = Query(default=None),
    _staff: StaffContext = Depends(require_permission(PermissionCode.NOTIFICATIONS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> NotificationTemplateListResponse:
    return await service.list_templates(db, event=event, channel=channel)


@admin_router.put(
    "/notification-templates/{template_id}", response_model=NotificationTemplateRead
)
async def update_notification_template(
    template_id: uuid.UUID,
    payload: NotificationTemplateUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.NOTIFICATIONS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> NotificationTemplateRead:
    return await service.update_template(
        db,
        actor=staff.user,
        template_id=template_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post(
    "/notification-templates/{template_id}/preview",
    response_model=NotificationTemplatePreviewResponse,
)
async def preview_notification_template(
    template_id: uuid.UUID,
    payload: NotificationTemplatePreviewRequest,
    _staff: StaffContext = Depends(require_permission(PermissionCode.NOTIFICATIONS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> NotificationTemplatePreviewResponse:
    return await service.preview_template(db, template_id=template_id, payload=payload)


@admin_router.post(
    "/notification-templates/{template_id}/test-send",
    response_model=NotificationTestSendResponse,
)
async def test_send_notification_template(
    template_id: uuid.UUID,
    payload: NotificationTemplateTestSendRequest,
    staff: StaffContext = Depends(require_permission(PermissionCode.NOTIFICATIONS_EDIT)),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> NotificationTestSendResponse:
    return await service.test_send_template(
        db,
        adapters,
        actor=staff.user,
        template_id=template_id,
        payload=payload,
    )


@admin_router.get("/notification-logs", response_model=CursorPage[NotificationLogRead])
async def list_notification_logs(
    event: str | None = Query(default=None),
    channel: str | None = Query(default=None),
    delivery_status: str | None = Query(default=None, alias="status"),
    booking_id: uuid.UUID | None = Query(default=None),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.NOTIFICATIONS_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[NotificationLogRead]:
    return await service.list_admin_logs(
        db,
        event=event,
        channel=channel,
        delivery_status=delivery_status,
        booking_id=booking_id,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )
