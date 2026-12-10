"""Venues API routers: public discovery/detail/availability/reviews/favourites and admin CRUD."""

import uuid
from datetime import date
from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.models.auth import User
from app.core.pagination import CursorPage, PaginationParams
from app.core.publishing import ArchiveOrDeleteResult, PublishReceipt, VersionHistoryItem
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.venues import service
from app.modules.venues.schemas import (
    AdminVenueRead,
    ReviewCreate,
    ReviewModerateRequest,
    ReviewRead,
    VenueBookingModePatch,
    VenueBookingModeResponse,
    VenueCoordinatorsRequest,
    VenueCreate,
    VenueDetailRead,
    VenueDraftPreviewResponse,
    VenuePublishRequest,
    VenueReviewsPage,
    VenueSummaryRead,
    VenueUpdate,
)

public_router = APIRouter(tags=["Venues"])
admin_router = APIRouter(prefix="/admin", tags=["Admin Venues"])


@public_router.get("/venues", response_model=CursorPage[VenueSummaryRead])
async def list_venues(
    capacity: int | None = Query(default=None, ge=1),
    selected_date: date | None = Query(default=None, alias="date"),
    available_only: bool = Query(default=False),
    pricing_mode: Literal["hourly", "daily"] = Query(default="hourly"),
    facilities: str | None = Query(
        default=None, description="Comma-separated facility slugs"
    ),
    min_price_paise: int | None = Query(default=None, ge=0),
    max_price_paise: int | None = Query(default=None, ge=0),
    category: str | None = Query(default=None),
    q: str | None = Query(default=None),
    sort: Literal[
        "featured", "price_asc", "price_desc", "capacity_asc", "capacity_desc", "rating_desc"
    ] = Query(default="featured"),
    pagination: PaginationParams = Depends(),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CursorPage[VenueSummaryRead]:
    fac_slugs = (
        [s.strip() for s in facilities.split(",") if s.strip()] if facilities else None
    )
    return await service.list_public_venues(
        db,
        redis,
        capacity=capacity,
        selected_date=selected_date,
        available_only=available_only,
        pricing_mode=pricing_mode,
        facilities=fac_slugs,
        min_price_paise=min_price_paise,
        max_price_paise=max_price_paise,
        category=category,
        q=q,
        sort=sort,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@public_router.get("/venues/{slug}", response_model=VenueDetailRead)
async def get_venue_detail(
    slug: str,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueDetailRead:
    return await service.get_public_venue_detail(db, redis, slug)


@public_router.get("/venues/{slug}/reviews", response_model=VenueReviewsPage)
async def get_venue_reviews(
    slug: str,
    pagination: PaginationParams = Depends(),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueReviewsPage:
    return await service.list_venue_reviews(
        db, redis, slug=slug, cursor=pagination.cursor, limit=pagination.limit
    )


@public_router.post(
    "/bookings/{booking_id}/review",
    response_model=ReviewRead,
    status_code=status.HTTP_201_CREATED,
)
async def create_booking_review(
    booking_id: uuid.UUID,
    payload: ReviewCreate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ReviewRead:
    return await service.create_booking_review(
        db, redis, user=user, booking_id=booking_id, payload=payload
    )


@public_router.get("/me/favourites", response_model=list[VenueSummaryRead])
async def list_my_favourites(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> list[VenueSummaryRead]:
    return await service.list_favourites(db, user=user)


@public_router.post("/me/favourites/{venue_id}")
async def add_my_favourite(
    venue_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    return await service.add_favourite(db, user=user, venue_id=venue_id)


@public_router.delete("/me/favourites/{venue_id}")
async def remove_my_favourite(
    venue_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> dict[str, Any]:
    return await service.remove_favourite(db, user=user, venue_id=venue_id)


@admin_router.get("/venues", response_model=list[AdminVenueRead])
async def admin_list_venues(
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> list[AdminVenueRead]:
    return await service.list_admin_venues(db, staff)


@admin_router.post("/venues", response_model=AdminVenueRead, status_code=status.HTTP_201_CREATED)
async def admin_create_venue(
    payload: VenueCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> AdminVenueRead:
    return await service.create_venue(
        db,
        redis,
        staff=staff,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/venues/{venue_id}", response_model=AdminVenueRead)
async def admin_get_venue(
    venue_id: uuid.UUID,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> AdminVenueRead:
    return await service.get_admin_venue(db, venue_id, staff)


@admin_router.put("/venues/{venue_id}", response_model=AdminVenueRead)
@admin_router.patch("/venues/{venue_id}", response_model=AdminVenueRead)
async def admin_update_venue(
    venue_id: uuid.UUID,
    payload: VenueUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> AdminVenueRead:
    return await service.update_venue(
        db,
        redis,
        staff=staff,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/venues/{venue_id}/draft", response_model=VenueDraftPreviewResponse)
async def admin_save_venue_draft(
    venue_id: uuid.UUID,
    payload: VenueUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> VenueDraftPreviewResponse:
    return await service.save_venue_draft(
        db,
        staff=staff,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/venues/{venue_id}/preview", response_model=VenueDraftPreviewResponse)
async def admin_preview_venue_draft(
    venue_id: uuid.UUID,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> VenueDraftPreviewResponse:
    return await service.preview_venue_draft(db, staff, venue_id)


@admin_router.post("/venues/{venue_id}/publish", response_model=PublishReceipt)
async def admin_publish_venue(
    venue_id: uuid.UUID,
    payload: VenuePublishRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.publish_venue_draft(
        db,
        redis,
        staff=staff,
        venue_id=venue_id,
        confirmation_token=payload.confirmation_token,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/venues/{venue_id}/versions", response_model=list[VersionHistoryItem])
async def admin_list_venue_versions(
    venue_id: uuid.UUID,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> list[VersionHistoryItem]:
    return await service.list_venue_versions(db, staff, venue_id)


@admin_router.post(
    "/venues/{venue_id}/versions/{version}/restore", response_model=PublishReceipt
)
async def admin_restore_venue_version(
    venue_id: uuid.UUID,
    version: int,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PublishReceipt:
    return await service.restore_venue_version(
        db,
        redis,
        staff=staff,
        venue_id=venue_id,
        version=version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.patch("/venues/{venue_id}/booking-mode", response_model=VenueBookingModeResponse)
async def admin_patch_venue_booking_mode(
    venue_id: uuid.UUID,
    payload: VenueBookingModePatch,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_BOOKING_MODE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> VenueBookingModeResponse:
    return await service.patch_booking_mode(
        db,
        redis,
        staff=staff,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/venues/{venue_id}/coordinators", response_model=list[uuid.UUID])
async def admin_replace_venue_coordinators(
    venue_id: uuid.UUID,
    payload: VenueCoordinatorsRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[uuid.UUID]:
    return await service.update_coordinators(
        db,
        staff=staff,
        venue_id=venue_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/venues/{venue_id}", response_model=ArchiveOrDeleteResult)
async def admin_delete_venue(
    venue_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.VENUES_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ArchiveOrDeleteResult:
    return await service.delete_or_archive_venue(
        db,
        redis,
        staff=staff,
        venue_id=venue_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.patch("/reviews/{review_id}", response_model=ReviewRead)
async def admin_moderate_review(
    review_id: uuid.UUID,
    payload: ReviewModerateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONTENT_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ReviewRead:
    return await service.moderate_review(
        db,
        redis,
        staff=staff,
        review_id=review_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
