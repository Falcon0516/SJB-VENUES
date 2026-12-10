"""Pricing API routers: public quote + admin simulator, rate cards, rules, tax, deposit, cancellation."""

import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.publishing import ArchiveOrDeleteResult
from app.core.rate_limit import rate_limit_ip
from app.core.redis import get_redis
from app.modules.pricing import service
from app.modules.pricing.schemas import (
    CancellationPreviewRequest,
    CancellationPreviewResponse,
    PriceQuote,
    PriceQuoteRequest,
    PricingRuleCreate,
    PricingRuleRead,
    PricingRuleUpdate,
    RateCardBulkPatchRequest,
    RateCardCreate,
    RateCardRead,
    RateCardUpdate,
)
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import DepositPolicyConfig, SettingUpdateRequest, TaxConfig

public_router = APIRouter(prefix="/pricing", tags=["Pricing"])
admin_router = APIRouter(prefix="/admin/pricing", tags=["Admin Pricing"])


@public_router.post(
    "/quote",
    response_model=PriceQuote,
    dependencies=[Depends(rate_limit_ip("pricing_quote", capacity=60, refill_per_second=1.0))],
)
async def get_public_price_quote(
    payload: PriceQuoteRequest,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PriceQuote:
    """Compute an authoritative server-side price breakdown with GST, deposit, and quote_hash."""
    return await service.compute_price_quote(db, redis, payload, allow_hidden_venue=False)


@admin_router.post("/simulate", response_model=PriceQuote)
async def simulate_admin_price(
    payload: PriceQuoteRequest,
    _staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> PriceQuote:
    """Built-in pricing simulator for the Admin Pricing editor (supports hidden/maintenance venues)."""
    return await service.compute_price_quote(db, redis, payload, allow_hidden_venue=True)


@admin_router.get("/rate-cards", response_model=list[RateCardRead])
async def list_rate_cards(
    venue_id: uuid.UUID | None = Query(default=None),
    renter_category: str | None = Query(default=None),
    _staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[RateCardRead]:
    return await service.list_rate_cards(db, venue_id=venue_id, renter_category=renter_category)


@admin_router.post("/rate-cards", response_model=RateCardRead, status_code=status.HTTP_201_CREATED)
async def create_rate_card(
    payload: RateCardCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> RateCardRead:
    return await service.create_rate_card(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.patch("/rate-cards/bulk", response_model=list[RateCardRead])
async def bulk_patch_rate_cards(
    payload: RateCardBulkPatchRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> list[RateCardRead]:
    return await service.bulk_patch_rate_cards(
        db,
        redis,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/rate-cards/{rate_card_id}", response_model=RateCardRead)
@admin_router.patch("/rate-cards/{rate_card_id}", response_model=RateCardRead)
async def update_rate_card(
    rate_card_id: uuid.UUID,
    payload: RateCardUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> RateCardRead:
    return await service.update_rate_card(
        db,
        redis,
        actor=staff.user,
        rate_card_id=rate_card_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/rate-cards/{rate_card_id}", response_model=ArchiveOrDeleteResult)
async def delete_rate_card(
    rate_card_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ArchiveOrDeleteResult:
    return await service.delete_or_archive_rate_card(
        db,
        redis,
        actor=staff.user,
        rate_card_id=rate_card_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/rules", response_model=list[PricingRuleRead])
async def list_pricing_rules(
    _staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> list[PricingRuleRead]:
    return await service.list_pricing_rules(db)


@admin_router.post("/rules", response_model=PricingRuleRead, status_code=status.HTTP_201_CREATED)
async def create_pricing_rule(
    payload: PricingRuleCreate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> PricingRuleRead:
    return await service.create_pricing_rule(
        db,
        actor=staff.user,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.put("/rules/{rule_id}", response_model=PricingRuleRead)
@admin_router.patch("/rules/{rule_id}", response_model=PricingRuleRead)
async def update_pricing_rule(
    rule_id: uuid.UUID,
    payload: PricingRuleUpdate,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> PricingRuleRead:
    return await service.update_pricing_rule(
        db,
        actor=staff.user,
        rule_id=rule_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.delete("/rules/{rule_id}", response_model=ArchiveOrDeleteResult)
async def delete_pricing_rule(
    rule_id: uuid.UUID,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PRICING_EDIT)),
    db: AsyncSession = Depends(get_db),
) -> ArchiveOrDeleteResult:
    return await service.delete_or_archive_pricing_rule(
        db,
        actor=staff.user,
        rule_id=rule_id,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.get("/tax")
async def get_tax_config(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    val = await settings_service.get_setting_value(db, redis, "tax.config")
    return dict(TaxConfig.model_validate(val).model_dump(mode="json"))


@admin_router.put("/tax")
async def update_tax_config(
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    updated = await settings_service.update_setting(
        db,
        redis,
        actor=staff.user,
        key="tax.config",
        raw_value=payload.value,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return dict(updated.value)


@admin_router.get("/deposit")
async def get_deposit_policy(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_DEPOSIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    val = await settings_service.get_setting_value(db, redis, "deposit.policy")
    return dict(DepositPolicyConfig.model_validate(val).model_dump(mode="json"))


@admin_router.put("/deposit")
async def update_deposit_policy(
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_DEPOSIT)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    updated = await settings_service.update_setting(
        db,
        redis,
        actor=staff.user,
        key="deposit.policy",
        raw_value=payload.value,
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    return dict(updated.value)


@admin_router.get("/cancellation")
async def get_cancellation_config(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_CANCELLATION)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    val = await settings_service.get_setting_value(db, redis, "cancellation.tiers")
    return dict(val)


@admin_router.put("/cancellation")
async def update_cancellation_config(
    payload: SettingUpdateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_CANCELLATION)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> dict[str, Any]:
    return await service.validate_and_update_cancellation_config(
        db,
        redis,
        actor=staff.user,
        raw_value=dict(payload.value) if isinstance(payload.value, dict) else {},
        change_note=payload.change_note,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/cancellation/preview", response_model=CancellationPreviewResponse)
async def preview_cancellation_refund(
    payload: CancellationPreviewRequest,
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_CANCELLATION)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CancellationPreviewResponse:
    return await service.preview_cancellation(db, redis, payload)
