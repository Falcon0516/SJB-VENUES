"""FastAPI routers for renter booking lifecycle, QR pass verify, internal bookings, priority & overrides."""

import uuid

from fastapi import APIRouter, Depends, Header, Query, Request, Response, status
from fastapi.responses import JSONResponse
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import ErrorCode, PermissionCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.pagination import CursorPage, PaginationParams
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.bookings import service
from app.modules.bookings.schemas import (
    BookingCancelRequest,
    BookingCancelResponse,
    BookingCreateRequest,
    BookingOverrideRequest,
    BookingPassRead,
    BookingRescheduleRequest,
    BookingRescheduleResponse,
    BookingSubmitRequest,
    BookingUpdateRequest,
    CallbackRequestCreate,
    CallbackRequestRead,
    CancelPreviewResponse,
    InternalBookingCreateRequest,
    PassVerifyResponse,
    PriorityReservationCreateRequest,
    PriorityReservationResponse,
    PriorityUndoRequest,
    RenterBookingDetailRead,
    RenterBookingSummaryRead,
)
from app.modules.rbac.deps import StaffContext, require_any_permission, require_permission

router = APIRouter(prefix="/bookings", tags=["Bookings"])
pass_router = APIRouter(tags=["Booking Pass"])
staff_router = APIRouter(prefix="/staff", tags=["Staff Bookings & Priority"])


@router.post(
    "",
    response_model=RenterBookingDetailRead,
    status_code=status.HTTP_201_CREATED,
)
async def create_booking(
    payload: BookingCreateRequest,
    request: Request,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> Response:
    """Create a booking (draft or submitted) idempotently with exclusion-constraint protection."""
    if not idempotency_key or not idempotency_key.strip():
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Idempotency-Key header is required.",
            details={"header": "Idempotency-Key"},
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        )
    body, status_code = await service.create_booking(
        db,
        redis,
        adapters,
        user=user,
        payload=payload,
        idempotency_key=idempotency_key.strip(),
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return JSONResponse(status_code=status_code, content=body)


@router.get("", response_model=CursorPage[RenterBookingSummaryRead])
async def list_my_bookings(
    tab: str | None = Query(default=None, pattern="^(upcoming|pending|past|cancelled)$"),
    status_filter: str | None = Query(default=None, alias="status"),
    pagination: PaginationParams = Depends(),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[RenterBookingSummaryRead]:
    """List current renter's bookings across tabs with cursor pagination."""
    return await service.list_my_bookings(
        db,
        user=user,
        tab=tab,
        status_filter=status_filter,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@router.get("/{booking_id}", response_model=RenterBookingDetailRead)
async def get_booking_detail(
    booking_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> RenterBookingDetailRead:
    return await service.get_my_booking_detail(
        db, user=user, booking_id=booking_id, settings=settings
    )


@router.patch("/{booking_id}", response_model=RenterBookingDetailRead)
async def update_booking(
    booking_id: uuid.UUID,
    payload: BookingUpdateRequest,
    request: Request,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> RenterBookingDetailRead:
    return await service.update_booking(
        db,
        redis,
        user=user,
        booking_id=booking_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post("/{booking_id}/submit", response_model=RenterBookingDetailRead)
async def submit_booking(
    booking_id: uuid.UUID,
    request: Request,
    payload: BookingSubmitRequest | None = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> RenterBookingDetailRead:
    return await service.submit_booking(
        db,
        redis,
        adapters,
        user=user,
        booking_id=booking_id,
        payload=payload or BookingSubmitRequest(),
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.get("/{booking_id}/cancel-preview", response_model=CancelPreviewResponse)
async def preview_cancellation(
    booking_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CancelPreviewResponse:
    return await service.preview_cancellation(
        db, redis, user=user, booking_id=booking_id, initiated_by_staff=False
    )


@router.post("/{booking_id}/cancel", response_model=BookingCancelResponse)
async def cancel_booking(
    booking_id: uuid.UUID,
    request: Request,
    payload: BookingCancelRequest | None = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BookingCancelResponse:
    return await service.cancel_booking(
        db,
        redis,
        adapters,
        actor_user=user,
        booking_id=booking_id,
        payload=payload or BookingCancelRequest(),
        initiated_by_staff=False,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post("/{booking_id}/reschedule", response_model=BookingRescheduleResponse)
async def reschedule_booking(
    booking_id: uuid.UUID,
    payload: BookingRescheduleRequest,
    request: Request,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BookingRescheduleResponse:
    return await service.reschedule_booking(
        db,
        redis,
        adapters,
        user=user,
        booking_id=booking_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post("/{booking_id}/acknowledge-conditions", response_model=RenterBookingDetailRead)
async def acknowledge_conditions(
    booking_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> RenterBookingDetailRead:
    return await service.acknowledge_conditions(db, user=user, booking_id=booking_id)


@router.post(
    "/{booking_id}/callback-request",
    response_model=CallbackRequestRead,
    status_code=status.HTTP_201_CREATED,
)
async def create_callback_request(
    booking_id: uuid.UUID,
    payload: CallbackRequestCreate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> CallbackRequestRead:
    return await service.request_callback(
        db, redis, adapters, user=user, booking_id=booking_id, payload=payload
    )


@router.get("/{booking_id}/pass", response_model=BookingPassRead)
async def get_booking_pass(
    booking_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> BookingPassRead:
    return await service.get_booking_pass(db, user=user, booking_id=booking_id)


@pass_router.get("/pass/verify/{token}", response_model=PassVerifyResponse)
async def verify_booking_pass(
    token: str,
    staff: StaffContext = Depends(
        require_any_permission(PermissionCode.BOOKINGS_VIEW, PermissionCode.VENUES_VIEW)
    ),
    db: AsyncSession = Depends(get_db),
) -> PassVerifyResponse:
    """Verify an HMAC-signed renter entry pass QR token."""
    return await service.verify_booking_pass(db, staff=staff, token=token)


@staff_router.post(
    "/bookings/internal",
    response_model=RenterBookingDetailRead,
    status_code=status.HTTP_201_CREATED,
)
async def create_internal_booking(
    payload: InternalBookingCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_INTERNAL_CREATE)),
    db: AsyncSession = Depends(get_db),
) -> RenterBookingDetailRead:
    return await service.create_internal_booking(
        db,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post("/bookings/{booking_id}/cancel", response_model=BookingCancelResponse)
async def staff_cancel_booking(
    booking_id: uuid.UUID,
    request: Request,
    payload: BookingCancelRequest | None = None,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_CANCEL)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BookingCancelResponse:
    return await service.cancel_booking(
        db,
        redis,
        adapters,
        actor_user=staff.user,
        booking_id=booking_id,
        payload=payload or BookingCancelRequest(),
        initiated_by_staff=True,
        staff=staff,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post("/bookings/{booking_id}/override", response_model=RenterBookingDetailRead)
async def override_booking(
    booking_id: uuid.UUID,
    payload: BookingOverrideRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_OVERRIDE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> RenterBookingDetailRead:
    return await service.override_booking(
        db,
        redis,
        adapters,
        staff=staff,
        booking_id=booking_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post(
    "/priority-reservations",
    response_model=PriorityReservationResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_priority_reservation(
    payload: PriorityReservationCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRIORITY_RESERVE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> PriorityReservationResponse:
    return await service.create_priority_reservation(
        db,
        redis,
        adapters,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.post(
    "/priority-reservations/{block_id}/undo",
    status_code=status.HTTP_204_NO_CONTENT,
)
async def undo_priority_reservation(
    block_id: uuid.UUID,
    payload: PriorityUndoRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRIORITY_RESERVE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> None:
    await service.undo_priority_reservation(
        db,
        redis,
        staff=staff,
        block_id=block_id,
        undo_token=payload.undo_token,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
