"""FastAPI routers for venue availability, search, holds, staff calendar, and blocks."""

import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import ErrorCode, PermissionCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.availability import service
from app.modules.availability.schemas import (
    AvailabilitySearchResponse,
    BlockCreateRequest,
    BlockCreateResponse,
    BlockRead,
    HoldCreateRequest,
    HoldRead,
    SlotGranularity,
    StaffCalendarResponse,
    VenueAvailabilityResponse,
)
from app.modules.rbac.deps import StaffContext, require_permission

public_router = APIRouter(tags=["Availability"])
holds_router = APIRouter(prefix="/bookings", tags=["Availability Holds"])
staff_router = APIRouter(prefix="/staff", tags=["Staff Calendar & Blocks"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Blocks"])


def _parse_venue_ids_params(raw_values: list[str] | None) -> list[uuid.UUID] | None:
    if not raw_values:
        return None
    parsed: list[uuid.UUID] = []
    for raw in raw_values:
        for token in raw.split(","):
            cleaned = token.strip()
            if not cleaned:
                continue
            try:
                parsed.append(uuid.UUID(cleaned))
            except ValueError as exc:
                raise AppError(
                    ErrorCode.VALIDATION_ERROR,
                    f"Invalid venue UUID: '{cleaned}'.",
                    status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                ) from exc
    return parsed or None


@public_router.get("/venues/{venue_id}/availability", response_model=VenueAvailabilityResponse)
async def get_venue_availability(
    venue_id: uuid.UUID,
    from_raw: str = Query(..., alias="from", description="Start date/datetime (ISO 8601)"),
    to_raw: str = Query(..., alias="to", description="End date/datetime (ISO 8601)"),
    granularity: SlotGranularity = Query(default="day"),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueAvailabilityResponse:
    """Return daily status, anonymised booked ranges, operating hours, and earliest bookable instant."""
    from_at = service.parse_flexible_datetime(from_raw, end_of_day_if_date=False)
    to_at = service.parse_flexible_datetime(to_raw, end_of_day_if_date=True)
    return await service.get_venue_availability(
        db,
        redis,
        venue_id=venue_id,
        from_at=from_at,
        to_at=to_at,
        granularity=granularity,
    )


@public_router.get("/availability/search", response_model=AvailabilitySearchResponse)
async def search_availability(
    starts_at: datetime = Query(...),
    ends_at: datetime = Query(...),
    venue_ids: list[str] | None = Query(default=None),
    attendees: int | None = Query(default=None, ge=1),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> AvailabilitySearchResponse:
    """Hard availability filter returning active venue IDs free for the requested window."""
    parsed_ids = _parse_venue_ids_params(venue_ids)
    return await service.search_available_venues(
        db,
        redis,
        starts_at=starts_at,
        ends_at=ends_at,
        venue_ids=parsed_ids,
        attendees=attendees,
    )


@holds_router.post("/holds", response_model=HoldRead, status_code=status.HTTP_201_CREATED)
async def create_hold(
    payload: HoldCreateRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> HoldRead:
    """Place an advisory Redis TTL checkout hold on a venue slot."""
    return await service.place_hold(db, redis, user=user, payload=payload)


@holds_router.delete("/holds/{hold_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_hold(
    hold_id: str,
    user: User = Depends(get_current_user),
    redis: Redis = Depends(get_redis),
) -> None:
    """Release an active checkout hold owned by the current user."""
    await service.release_hold(redis, user=user, hold_id=hold_id)


@staff_router.get("/calendar", response_model=StaffCalendarResponse)
async def get_staff_calendar(
    from_raw: str = Query(..., alias="from"),
    to_raw: str = Query(..., alias="to"),
    venues: list[str] | None = Query(default=None),
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> StaffCalendarResponse:
    """Return staff resource calendar events with canonical colour keys."""
    from_at = service.parse_flexible_datetime(from_raw, end_of_day_if_date=False)
    to_at = service.parse_flexible_datetime(to_raw, end_of_day_if_date=True)
    parsed_venues = _parse_venue_ids_params(venues)
    return await service.get_staff_calendar(
        db,
        staff=staff,
        from_at=from_at,
        to_at=to_at,
        requested_venue_ids=parsed_venues,
    )


@staff_router.get("/blocks", response_model=list[BlockRead])
async def list_staff_blocks(
    venue_id: uuid.UUID | None = Query(default=None),
    from_raw: str | None = Query(default=None, alias="from"),
    to_raw: str | None = Query(default=None, alias="to"),
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> list[BlockRead]:
    from_at = service.parse_flexible_datetime(from_raw) if from_raw else None
    to_at = service.parse_flexible_datetime(to_raw, end_of_day_if_date=True) if to_raw else None
    return await service.list_staff_blocks(db, staff=staff, venue_id=venue_id, from_at=from_at, to_at=to_at)


@staff_router.post("/blocks", response_model=BlockCreateResponse, status_code=status.HTTP_201_CREATED)
async def create_staff_blocks(
    payload: BlockCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_INTERNAL_CREATE)),
    db: AsyncSession = Depends(get_db),
) -> BlockCreateResponse:
    """Create one or recurring weekly maintenance/exam/holiday/institute blocks."""
    return await service.create_blocks(
        db,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_router.delete("/blocks/{block_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_staff_block(
    block_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_INTERNAL_CREATE)),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.delete_block(
        db,
        staff=staff,
        block_id=block_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/blocks", response_model=list[BlockRead])
async def list_admin_blocks(
    venue_id: uuid.UUID | None = Query(default=None),
    from_raw: str | None = Query(default=None, alias="from"),
    to_raw: str | None = Query(default=None, alias="to"),
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> list[BlockRead]:
    from_at = service.parse_flexible_datetime(from_raw) if from_raw else None
    to_at = service.parse_flexible_datetime(to_raw, end_of_day_if_date=True) if to_raw else None
    return await service.list_staff_blocks(db, staff=staff, venue_id=venue_id, from_at=from_at, to_at=to_at)


@admin_router.post("/blocks", response_model=BlockCreateResponse, status_code=status.HTTP_201_CREATED)
async def create_admin_blocks(
    payload: BlockCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_INTERNAL_CREATE)),
    db: AsyncSession = Depends(get_db),
) -> BlockCreateResponse:
    return await service.create_blocks(
        db,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/blocks/{block_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_admin_block(
    block_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_INTERNAL_CREATE)),
    db: AsyncSession = Depends(get_db),
) -> None:
    await service.delete_block(
        db,
        staff=staff,
        block_id=block_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
