"""Pricing service: quote computation, rate card & rule management, and configurable policy endpoints."""

import contextlib
import uuid
from datetime import datetime
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, RenterCategory
from app.core.errors import AppError
from app.core.models.auth import Profile, User
from app.core.models.venues import PricingRule, RateCard, Venue
from app.core.publishing import ArchiveOrDeleteResult, invalidate_caches
from app.core.time import utc_now
from app.modules.audit import service as audit_service
from app.modules.pricing import repository
from app.modules.pricing.calculator import (
    AddonPricingInput,
    PricingRuleInput,
    RateCardInput,
    VenuePricingInput,
    calculate_cancellation_refund,
    calculate_quote,
    generate_rule_summary,
)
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
    SelectedAddonRequest,
)
from app.modules.realtime import service as realtime_service
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import CancellationConfig, DepositPolicyConfig, TaxConfig


def _rule_to_read(rule: PricingRule) -> PricingRuleRead:
    return PricingRuleRead(
        id=rule.id,
        name=rule.name,
        scope=rule.scope,
        venue_id=rule.venue_id,
        renter_category=rule.renter_category,
        type=rule.type,
        config=dict(rule.config),
        priority=rule.priority,
        is_active=rule.is_active,
        summary=generate_rule_summary(
            rule_type=rule.type,
            scope=rule.scope,
            config=dict(rule.config),
            name=rule.name,
        ),
        archived_at=rule.archived_at,
        created_at=rule.created_at,
        updated_at=rule.updated_at,
    )


async def compute_price_quote(
    db: AsyncSession,
    redis: Redis,
    payload: PriceQuoteRequest,
    *,
    allow_hidden_venue: bool = False,
) -> PriceQuote:
    venue = await repository.get_venue_by_id(db, payload.venue_id)
    if venue is None or (not allow_hidden_venue and venue.status != "active"):
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue not found or unavailable.",
            details={"venue_id": str(payload.venue_id)},
            status_code=status.HTTP_404_NOT_FOUND,
        )

    rate_card = await repository.get_rate_card_for_venue(
        db, venue.id, payload.renter_category.value
    )
    if rate_card is None and payload.renter_category == RenterCategory.INTERNAL:
        rate_card_input = RateCardInput(
            renter_category=RenterCategory.INTERNAL,
            hourly_paise=0,
            half_day_paise=0,
            full_day_paise=0,
        )
    elif rate_card is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"No active rate card found for renter category '{payload.renter_category.value}'.",
            details={"venue_id": str(venue.id), "renter_category": payload.renter_category.value},
            status_code=status.HTTP_404_NOT_FOUND,
        )
    else:
        rate_card_input = RateCardInput(
            renter_category=RenterCategory(rate_card.renter_category),
            hourly_paise=rate_card.hourly_paise,
            half_day_paise=rate_card.half_day_paise,
            full_day_paise=rate_card.full_day_paise,
            half_day_hours=rate_card.half_day_hours,
            full_day_hours=rate_card.full_day_hours,
            weekend_rule=dict(rate_card.weekend_rule) if rate_card.weekend_rule else None,
            peak_rule=dict(rate_card.peak_rule) if rate_card.peak_rule else None,
        )

    addon_ids = [item.addon_id for item in payload.addons]
    addons_map = await repository.fetch_venue_addons_for_quote(db, venue.id, addon_ids)
    addon_inputs: list[AddonPricingInput] = []
    for item in payload.addons:
        found = addons_map.get(item.addon_id)
        if found is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                f"Add-on '{item.addon_id}' not found or inactive.",
                details={"addon_id": str(item.addon_id)},
                status_code=status.HTTP_404_NOT_FOUND,
            )
        addon, venue_addon = found
        max_qty = (
            venue_addon.max_qty_override
            if venue_addon and venue_addon.max_qty_override is not None
            else addon.max_qty
        )
        if item.qty < addon.min_qty or item.qty > max_qty:
            raise AppError(
                ErrorCode.ADDON_STOCK,
                f"Add-on '{addon.name}' quantity must be between {addon.min_qty} and {max_qty}.",
                details={"addon_id": str(addon.id), "min_qty": addon.min_qty, "max_qty": max_qty},
                status_code=status.HTTP_409_CONFLICT,
            )
        unit_price = (
            venue_addon.price_override_paise
            if venue_addon and venue_addon.price_override_paise is not None
            else addon.price_paise
        )
        addon_inputs.append(
            AddonPricingInput(
                addon_id=addon.id,
                name=addon.name,
                unit=addon.unit,
                qty=item.qty,
                unit_price_paise=unit_price,
                is_included=bool(venue_addon.is_included) if venue_addon else False,
            )
        )

    rules = await repository.list_active_pricing_rules(db)
    rule_inputs = [
        PricingRuleInput(
            id=r.id,
            name=r.name,
            scope=r.scope,
            venue_id=r.venue_id,
            renter_category=r.renter_category,
            type=r.type,
            config=dict(r.config),
            priority=r.priority,
            is_active=r.is_active,
        )
        for r in rules
    ]

    tax_raw = await settings_service.get_setting_value(db, redis, "tax.config")
    deposit_raw = await settings_service.get_setting_value(db, redis, "deposit.policy")
    tax_cfg = TaxConfig.model_validate(tax_raw)
    deposit_cfg = DepositPolicyConfig.model_validate(deposit_raw)

    return calculate_quote(
        venue=VenuePricingInput(
            id=venue.id,
            name=venue.name,
            slug=venue.slug,
            cleaning_fee_paise=venue.cleaning_fee_paise,
            hours=dict(venue.hours),
            deposit_override=dict(venue.deposit_override) if venue.deposit_override else None,
            cancellation_override=(
                dict(venue.cancellation_override) if venue.cancellation_override else None
            ),
            tags=list(venue.tags),
        ),
        rate_card=rate_card_input,
        renter_category=payload.renter_category,
        starts_at=payload.starts_at,
        ends_at=payload.ends_at,
        addons=addon_inputs,
        pricing_rules=rule_inputs,
        tax_config=tax_cfg,
        deposit_policy=deposit_cfg,
        customer_state_code=payload.customer_state_code,
        promo_code=payload.promo_code,
        include_deposit=payload.include_deposit,
    )


async def list_rate_cards(
    db: AsyncSession,
    *,
    venue_id: uuid.UUID | None = None,
    renter_category: str | None = None,
) -> list[RateCardRead]:
    rows = await repository.list_rate_cards(db, venue_id=venue_id, renter_category=renter_category)
    return [RateCardRead.model_validate(r) for r in rows]


_SYNCED_EXTERNAL_CATEGORIES = {
    RenterCategory.EXTERNAL_ORGANISATION.value,
    RenterCategory.EXTERNAL_INDIVIDUAL.value,
}


async def _publish_rate_card_changed(
    redis: Redis,
    *,
    action: str,
    venue_ids: list[uuid.UUID],
    actor_id: uuid.UUID,
) -> None:
    with contextlib.suppress(Exception):
        # Never roll back or fail a committed rate-card save due to pub/sub hiccups.
        await realtime_service.publish_staff_event(
            redis,
            event_type="calendar.changed",
            payload={
                "reason": action,
                "venue_ids": [str(vid) for vid in venue_ids],
            },
            actor_id=actor_id,
        )


async def _sync_sibling_external_rate_cards(
    db: AsyncSession,
    *,
    source: RateCard,
    fields_to_mirror: dict[str, int | None],
) -> list[RateCard]:
    """Mirror updated external rate fields across Organisation and Individual cards for a venue."""
    if (
        source.renter_category not in _SYNCED_EXTERNAL_CATEGORIES
        or not fields_to_mirror
    ):
        return []
    siblings = await repository.list_rate_cards(db, venue_id=source.venue_id)
    synced: list[RateCard] = []
    for sib in siblings:
        if sib.id == source.id or sib.renter_category not in _SYNCED_EXTERNAL_CATEGORIES:
            continue
        changed = False
        for field_name, val in fields_to_mirror.items():
            if getattr(sib, field_name) != val:
                setattr(sib, field_name, val)
                changed = True
        if changed:
            synced.append(sib)
    return synced


async def create_rate_card(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: RateCardCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> RateCardRead:
    venue = await repository.get_venue_by_id(db, payload.venue_id)
    if venue is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Venue not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    row = RateCard(
        venue_id=payload.venue_id,
        renter_category=payload.renter_category.value,
        hourly_paise=payload.hourly_paise,
        half_day_paise=payload.half_day_paise,
        full_day_paise=payload.full_day_paise,
        half_day_hours=payload.half_day_hours,
        full_day_hours=payload.full_day_hours,
        weekend_rule=payload.weekend_rule,
        peak_rule=payload.peak_rule,
        is_active=payload.is_active,
    )
    db.add(row)
    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.CONFLICT,
            "A rate card already exists for this venue and renter category.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    await audit_service.log(
        db,
        actor,
        "rate_card.create",
        "rate_card",
        row.id,
        after=RateCardRead.model_validate(row).model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis, exact_keys=["venues:list", f"venue:{venue.slug}"], prefixes=["venues:list:"]
    )
    await _publish_rate_card_changed(
        redis,
        action="rate_card.created",
        venue_ids=[venue.id],
        actor_id=actor.id,
    )
    return RateCardRead.model_validate(row)


async def update_rate_card(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    rate_card_id: uuid.UUID,
    payload: RateCardUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> RateCardRead:
    row = await repository.get_rate_card_by_id(db, rate_card_id)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Rate card not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    before = RateCardRead.model_validate(row).model_dump(mode="json")
    patch_data = payload.model_dump(exclude_unset=True)
    for field_name, val in patch_data.items():
        setattr(row, field_name, val)

    if row.full_day_hours < row.half_day_hours:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "full_day_hours must be >= half_day_hours.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if row.hourly_paise is None and row.half_day_paise is None and row.full_day_paise is None:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "At least one rate tier (hourly, half_day, or full_day) must be configured.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    mirror_fields = {
        k: patch_data[k]
        for k in ("hourly_paise", "half_day_paise", "full_day_paise")
        if k in patch_data
    }
    await _sync_sibling_external_rate_cards(
        db, source=row, fields_to_mirror=mirror_fields
    )

    await db.flush()
    after = RateCardRead.model_validate(row).model_dump(mode="json")
    await audit_service.log(
        db,
        actor,
        "rate_card.update",
        "rate_card",
        row.id,
        before=before,
        after=after,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    venue = await repository.get_venue_by_id(db, row.venue_id)
    await invalidate_caches(
        redis,
        exact_keys=["venues:list", *([f"venue:{venue.slug}"] if venue else [])],
        prefixes=["venues:list:"],
    )
    await _publish_rate_card_changed(
        redis,
        action="rate_card.updated",
        venue_ids=[row.venue_id],
        actor_id=actor.id,
    )
    return RateCardRead.model_validate(row)


async def bulk_patch_rate_cards(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: RateCardBulkPatchRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[RateCardRead]:
    updated_rows: list[RateCard] = []
    venue_ids: set[uuid.UUID] = set()
    changed_by_venue: dict[uuid.UUID, tuple[RateCard, dict[str, int | None]]] = {}
    for item in payload.items:
        row = await repository.get_rate_card_by_id(db, item.id)
        if row is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                f"Rate card '{item.id}' not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )
        before = RateCardRead.model_validate(row).model_dump(mode="json")
        patch_data = item.model_dump(exclude={"id"}, exclude_unset=True)
        for field_name, val in patch_data.items():
            setattr(row, field_name, val)
        if row.full_day_hours < row.half_day_hours:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                f"Rate card '{item.id}': full_day_hours must be >= half_day_hours.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        venue_ids.add(row.venue_id)
        if row.renter_category in _SYNCED_EXTERNAL_CATEGORIES:
            for field_name in ("hourly_paise", "half_day_paise", "full_day_paise"):
                if field_name in patch_data and before.get(field_name) != patch_data[field_name]:
                    src, fields = changed_by_venue.get(row.venue_id, (row, {}))
                    fields[field_name] = patch_data[field_name]
                    changed_by_venue[row.venue_id] = (src, fields)
        await db.flush()
        after = RateCardRead.model_validate(row).model_dump(mode="json")
        await audit_service.log(
            db,
            actor,
            "rate_card.bulk_update",
            "rate_card",
            row.id,
            before=before,
            after=after,
            ip=ip,
            request_id=request_id,
        )
        updated_rows.append(row)

    # Mirror any edited external rate fields so Organisation & Individual stay identical.
    for _vid, (src, mirror_fields) in changed_by_venue.items():
        await _sync_sibling_external_rate_cards(
            db, source=src, fields_to_mirror=mirror_fields
        )
    await db.flush()
    updated = [RateCardRead.model_validate(r) for r in updated_rows]
    await db.commit()
    exact = ["venues:list"]
    for vid in venue_ids:
        v = await repository.get_venue_by_id(db, vid)
        if v:
            exact.append(f"venue:{v.slug}")
    await invalidate_caches(redis, exact_keys=exact, prefixes=["venues:list:"])
    await _publish_rate_card_changed(
        redis,
        action="rate_card.bulk_updated",
        venue_ids=list(venue_ids),
        actor_id=actor.id,
    )
    return updated


async def delete_or_archive_rate_card(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    rate_card_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> ArchiveOrDeleteResult:
    row = await repository.get_rate_card_by_id(db, rate_card_id)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Rate card not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    ref_count = await repository.count_venue_bookings(db, row.venue_id)
    before = RateCardRead.model_validate(row).model_dump(mode="json")
    if ref_count > 0:
        now = utc_now()
        row.archived_at = now
        row.is_active = False
        await audit_service.log(
            db,
            actor,
            "rate_card.archive",
            "rate_card",
            row.id,
            before=before,
            after={"archived_at": now.isoformat(), "reference_count": ref_count},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await invalidate_caches(redis, exact_keys=["venues:list"], prefixes=["venues:list:"])
        return ArchiveOrDeleteResult(
            status="ARCHIVED",
            entity="rate_card",
            entity_id=str(row.id),
            reference_count=ref_count,
            archived_at=now,
        )

    await db.delete(row)
    await audit_service.log(
        db,
        actor,
        "rate_card.delete",
        "rate_card",
        rate_card_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list"], prefixes=["venues:list:"])
    return ArchiveOrDeleteResult(
        status="DELETED",
        entity="rate_card",
        entity_id=str(rate_card_id),
        reference_count=0,
    )


async def list_pricing_rules(db: AsyncSession) -> list[PricingRuleRead]:
    rows = await repository.list_all_pricing_rules(db)
    return [_rule_to_read(r) for r in rows]


async def create_pricing_rule(
    db: AsyncSession,
    *,
    actor: User,
    payload: PricingRuleCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> PricingRuleRead:
    if payload.venue_id is not None and await repository.get_venue_by_id(db, payload.venue_id) is None:
        raise AppError(ErrorCode.NOT_FOUND, "Target venue not found.", status_code=status.HTTP_404_NOT_FOUND)
    row = PricingRule(
        name=payload.name,
        scope=payload.scope.value,
        venue_id=payload.venue_id,
        renter_category=payload.renter_category.value if payload.renter_category else None,
        type=payload.type.value,
        config=payload.config,
        priority=payload.priority,
        is_active=payload.is_active,
    )
    db.add(row)
    await db.flush()
    out = _rule_to_read(row)
    await audit_service.log(
        db,
        actor,
        "pricing_rule.create",
        "pricing_rule",
        row.id,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return out


async def update_pricing_rule(
    db: AsyncSession,
    *,
    actor: User,
    rule_id: uuid.UUID,
    payload: PricingRuleUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> PricingRuleRead:
    row = await repository.get_pricing_rule_by_id(db, rule_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Pricing rule not found.", status_code=status.HTTP_404_NOT_FOUND)
    before = _rule_to_read(row).model_dump(mode="json")
    data = payload.model_dump(exclude_unset=True)
    for k, v in data.items():
        if k in {"scope", "type", "renter_category"} and v is not None:
            setattr(row, k, v.value if hasattr(v, "value") else v)
        else:
            setattr(row, k, v)
    if row.config:
        pct = row.config.get("percent")
        if pct is not None and not (0 <= int(pct) <= 100):
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "config.percent must be between 0 and 100.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
    await db.flush()
    out = _rule_to_read(row)
    await audit_service.log(
        db,
        actor,
        "pricing_rule.update",
        "pricing_rule",
        row.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return out


async def delete_or_archive_pricing_rule(
    db: AsyncSession,
    *,
    actor: User,
    rule_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> ArchiveOrDeleteResult:
    row = await repository.get_pricing_rule_by_id(db, rule_id)
    if row is None:
        raise AppError(ErrorCode.NOT_FOUND, "Pricing rule not found.", status_code=status.HTTP_404_NOT_FOUND)
    ref_count = await repository.count_venue_bookings(db, row.venue_id) if row.venue_id else 0
    before = _rule_to_read(row).model_dump(mode="json")
    if ref_count > 0:
        now = utc_now()
        row.archived_at = now
        row.is_active = False
        await audit_service.log(
            db,
            actor,
            "pricing_rule.archive",
            "pricing_rule",
            row.id,
            before=before,
            after={"archived_at": now.isoformat(), "reference_count": ref_count},
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        return ArchiveOrDeleteResult(
            status="ARCHIVED",
            entity="pricing_rule",
            entity_id=str(row.id),
            reference_count=ref_count,
            archived_at=now,
        )
    await db.delete(row)
    await audit_service.log(
        db,
        actor,
        "pricing_rule.delete",
        "pricing_rule",
        rule_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return ArchiveOrDeleteResult(
        status="DELETED",
        entity="pricing_rule",
        entity_id=str(rule_id),
        reference_count=0,
    )


async def validate_and_update_cancellation_config(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    raw_value: dict[str, Any],
    change_note: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    try:
        cfg = CancellationConfig.model_validate(raw_value)
    except Exception as exc:
        raise AppError(
            ErrorCode.CONFIG_INVALID,
            "Invalid cancellation configuration.",
            details={"error": str(exc)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    hours_list = [t.min_hours_before for t in cfg.tiers]
    if 0 not in hours_list:
        raise AppError(
            ErrorCode.CONFIG_INVALID,
            "Cancellation tiers must cover 0 hours before start (include min_hours_before=0).",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if len(set(hours_list)) != len(hours_list):
        raise AppError(
            ErrorCode.CONFIG_INVALID,
            "Cancellation tiers cannot have duplicate min_hours_before values.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    cfg.tiers = sorted(cfg.tiers, key=lambda t: t.min_hours_before, reverse=True)
    updated = await settings_service.update_setting(
        db,
        redis,
        actor=actor,
        key="cancellation.tiers",
        raw_value=cfg.model_dump(mode="json"),
        change_note=change_note,
        ip=ip,
        request_id=request_id,
    )
    return dict(updated.value)


async def preview_cancellation(
    db: AsyncSession,
    redis: Redis,
    payload: CancellationPreviewRequest,
) -> CancellationPreviewResponse:
    policy_raw = await settings_service.get_setting_value(db, redis, "cancellation.tiers")
    if payload.venue_id is not None:
        venue = await repository.get_venue_by_id(db, payload.venue_id)
        if venue is None:
            raise AppError(
                ErrorCode.NOT_FOUND, "Venue not found.", status_code=status.HTTP_404_NOT_FOUND
            )
        if venue.cancellation_override:
            policy_raw = venue.cancellation_override
    policy = CancellationConfig.model_validate(policy_raw)
    return calculate_cancellation_refund(
        policy=policy,
        booking_amount_paise=payload.booking_amount_paise,
        hours_before=payload.hours_before,
        initiated_by=payload.initiated_by,
        rental_paise=payload.rental_paise,
        addons_paise=payload.addons_paise,
        cleaning_paise=payload.cleaning_paise,
    )


async def calculate_booking_quote(
    db: AsyncSession,
    redis: Redis,
    *,
    venue: Venue,
    renter_type: str,
    user: User,
    starts_at: datetime,
    ends_at: datetime,
    addons: list[dict[str, Any]],
) -> dict[str, Any]:
    """Compatibility hook invoked by bookings pricing_bridge to use the authoritative calculator."""
    prof = (
        await db.execute(select(Profile).where(Profile.user_id == user.id))
    ).scalar_one_or_none()
    state_code = prof.billing_state_code if prof else None
    req = PriceQuoteRequest(
        venue_id=venue.id,
        renter_category=RenterCategory(renter_type),
        starts_at=starts_at,
        ends_at=ends_at,
        addons=[
            SelectedAddonRequest(addon_id=uuid.UUID(str(a["addon_id"])), qty=int(a["qty"]))
            for a in addons
            if int(a.get("qty", 0)) > 0
        ],
        customer_state_code=state_code,
    )
    quote = await compute_price_quote(db, redis, req, allow_hidden_venue=True)
    addon_lines: list[dict[str, Any]] = []
    for line in quote.lines:
        if line.category == "addons" and line.key.startswith("addon:"):
            aid_str = line.key.split(":", 1)[1]
            qty_part = line.quantity.split(" ", 1)[0]
            addon_lines.append(
                {
                    "addon_id": aid_str,
                    "addon_name_snapshot": line.label,
                    "unit": line.unit,
                    "qty": int(qty_part),
                    "unit_price_paise": line.unit_price_paise,
                    "total_paise": line.amount_paise,
                }
            )
    return {
        "rental_paise": quote.rental_paise,
        "surcharge_paise": quote.surcharges_paise,
        "addons_total_paise": quote.addons_paise,
        "cleaning_paise": quote.cleaning_paise,
        "discount_paise": quote.discounts_paise,
        "taxable_subtotal_paise": quote.subtotal_paise,
        "tax_paise": quote.tax_paise,
        "cgst_paise": quote.cgst_paise,
        "sgst_paise": quote.sgst_paise,
        "igst_paise": quote.igst_paise,
        "deposit_paise": quote.deposit_paise,
        "total_paise": quote.total_paise,
        "quote_hash": quote.quote_hash,
        "addon_lines": addon_lines,
        "snapshot": quote.snapshot(),
    }
