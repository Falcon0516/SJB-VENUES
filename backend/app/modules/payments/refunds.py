"""Refund engine, cancellation tier refund arithmetic, and credit-note issuance."""

from dataclasses import dataclass
from datetime import datetime
from decimal import ROUND_HALF_UP, Decimal
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.enums import (
    BookingEventType,
    ErrorCode,
    NotificationEvent,
    PaymentStatus,
    RefundStatus,
)
from app.core.errors import AppError
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingEvent
from app.core.models.payments import Payment, Refund
from app.core.models.venues import Venue
from app.core.money import format_inr
from app.core.time import ensure_utc, utc_now
from app.modules.audit import service as audit_service
from app.modules.invoices import service as invoice_service
from app.modules.notifications import service as notification_service
from app.modules.payments import repository
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import CancellationConfig

logger = get_logger("app.modules.payments.refunds")


@dataclass(frozen=True, slots=True)
class CancellationRefundBreakdown:
    refund_percent: int
    refundable_base_paise: int
    non_refundable_fees_paise: int
    base_refund_paise: int
    deposit_refund_paise: int
    total_refund_paise: int
    hours_before_start: float


def compute_cancellation_refund(
    *,
    cancellation_config: CancellationConfig | dict[str, Any],
    price_snapshot: dict[str, Any],
    starts_at: datetime,
    cancelled_at: datetime | None = None,
    venue_override: dict[str, Any] | None = None,
    staff_initiated: bool = False,
    institute_priority: bool = False,
    deposit_forfeited: bool = False,
) -> CancellationRefundBreakdown:
    """Compute cancellation refund amount using tier table, applies_to, and deposit rules."""
    merged_cfg = dict(
        cancellation_config.model_dump()
        if isinstance(cancellation_config, CancellationConfig)
        else cancellation_config
    )
    if venue_override:
        merged_cfg.update({k: v for k, v in venue_override.items() if v is not None})
    cfg = CancellationConfig.model_validate(merged_cfg)

    now = ensure_utc(cancelled_at or utc_now())
    start_utc = ensure_utc(starts_at)
    hours_before = max(0.0, (start_utc - now).total_seconds() / 3600.0)

    if institute_priority:
        refund_percent = cfg.institute_priority_refund_percent
    elif staff_initiated:
        refund_percent = cfg.staff_initiated_refund_percent
    else:
        sorted_tiers = sorted(cfg.tiers, key=lambda t: t.min_hours_before, reverse=True)
        refund_percent = 0
        for tier in sorted_tiers:
            if hours_before >= tier.min_hours_before:
                refund_percent = tier.refund_percent
                break

    snap = price_snapshot or {}
    applies = set(cfg.applies_to)
    base_paise = 0

    raw_lines = snap.get("lines")
    if isinstance(raw_lines, list) and raw_lines:
        for item in raw_lines:
            if not isinstance(item, dict):
                continue
            cat = str(item.get("category") or item.get("key") or "rental")
            if cat == "surcharge":
                cat = "rental"
            if cat in applies:
                base_paise += max(0, int(item.get("amount_paise") or item.get("taxable_paise") or 0))
    else:
        if "rental" in applies:
            rental = int(snap.get("rental_paise") or snap.get("base_rate_paise") or 0) + int(
                snap.get("surcharges_paise")
                or snap.get("surcharge_paise")
                or (
                    int(snap.get("weekend_surcharge_paise") or 0)
                    + int(snap.get("peak_surcharge_paise") or 0)
                )
            )
            base_paise += max(0, rental)
        if "addons" in applies:
            base_paise += max(0, int(snap.get("addons_paise") or snap.get("addons_total_paise") or 0))
        if "cleaning" in applies:
            base_paise += max(0, int(snap.get("cleaning_paise") or 0))

    # Proportional tax inclusion if invoice_total exists and base_paise > 0
    if base_paise == 0:
        deposit_only = invoice_service.extract_deposit_paise(snap)
        base_paise = max(0, int(snap.get("total_paise") or 0) - deposit_only)
    else:
        discount = max(0, int(snap.get("discounts_paise") or snap.get("discount_paise") or 0))
        tax_paise = max(0, int(snap.get("tax_paise") or snap.get("tax_total_paise") or 0))
        base_paise = max(0, base_paise - discount) + tax_paise

    refundable_base = max(0, base_paise - cfg.non_refundable_fees_paise)
    base_refund = int(
        (Decimal(refundable_base) * Decimal(refund_percent) / Decimal(100)).quantize(
            Decimal("1"), rounding=ROUND_HALF_UP
        )
    )
    deposit_paise = 0 if deposit_forfeited else invoice_service.extract_deposit_paise(snap)
    total_refund = base_refund + deposit_paise

    return CancellationRefundBreakdown(
        refund_percent=refund_percent,
        refundable_base_paise=refundable_base,
        non_refundable_fees_paise=cfg.non_refundable_fees_paise,
        base_refund_paise=base_refund,
        deposit_refund_paise=deposit_paise,
        total_refund_paise=total_refund,
        hours_before_start=hours_before,
    )


def _map_provider_refund_status(raw_status: str) -> str:
    lowered = raw_status.lower()
    if lowered == "processed":
        return RefundStatus.PROCESSED.value
    if lowered == "failed":
        return RefundStatus.FAILED.value
    return RefundStatus.PENDING.value


async def sync_payment_refund_status(db: AsyncSession, payment: Payment) -> None:
    """Update Payment.status to REFUNDED or PARTIALLY_REFUNDED from processed refunds."""
    await db.flush()
    processed_total = await repository.sum_processed_refunds(db, payment.id)
    if processed_total <= 0:
        if payment.status in (PaymentStatus.REFUNDED.value, PaymentStatus.PARTIALLY_REFUNDED.value):
            payment.status = PaymentStatus.CAPTURED.value
    elif processed_total >= payment.amount_paise:
        payment.status = PaymentStatus.REFUNDED.value
    else:
        payment.status = PaymentStatus.PARTIALLY_REFUNDED.value


class RefundService:
    """Service coordinating provider refund execution, credit notes, audit, and notifications."""

    @staticmethod
    async def issue(
        db: AsyncSession,
        redis: Redis,
        settings: Settings,
        adapters: AdapterRegistry,
        *,
        booking: Booking,
        amount_paise: int,
        reason: str,
        actor: User | None = None,
        payment: Payment | None = None,
        generate_credit_note: bool = True,
        notify_event: NotificationEvent | None = NotificationEvent.REFUND_ISSUED,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> Refund:
        if amount_paise <= 0:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                "Refund amount must be greater than zero.",
                status_code=status.HTTP_409_CONFLICT,
            )

        target_payment = payment or await repository.get_latest_captured_payment_for_booking(
            db, booking.id
        )
        if target_payment is None:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                "No captured payment found for this booking.",
                status_code=status.HTTP_409_CONFLICT,
            )

        locked_payment = await repository.get_payment_by_id(
            db, target_payment.id, for_update=True
        )
        assert locked_payment is not None

        if locked_payment.status not in {
            PaymentStatus.CAPTURED.value,
            PaymentStatus.PARTIALLY_REFUNDED.value,
        }:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                f"Payment in status '{locked_payment.status}' cannot be refunded.",
                status_code=status.HTTP_409_CONFLICT,
            )

        already_refunded = await repository.sum_non_failed_refunds(db, locked_payment.id)
        refundable_remainder = locked_payment.amount_paise - already_refunded
        if amount_paise > refundable_remainder:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                "Requested refund exceeds remaining refundable balance.",
                details={
                    "requested_paise": amount_paise,
                    "refundable_remainder_paise": refundable_remainder,
                },
                status_code=status.HTTP_409_CONFLICT,
            )

        provider_payment_ref = locked_payment.razorpay_payment_id or str(locked_payment.id)
        provider_res = await adapters.payment.create_refund(
            payment_id=provider_payment_ref,
            amount_paise=amount_paise,
            notes={
                "booking_id": str(booking.id),
                "booking_reference": booking.reference,
                "reason": reason[:200],
            },
        )
        refund_status = _map_provider_refund_status(provider_res.status)
        now = utc_now()

        refund = Refund(
            payment_id=locked_payment.id,
            booking_id=booking.id,
            razorpay_refund_id=provider_res.refund_id,
            amount_paise=amount_paise,
            reason=reason,
            status=refund_status,
            initiated_by=actor.id if actor else None,
            processed_at=now if refund_status == RefundStatus.PROCESSED.value else None,
        )
        db.add(refund)
        await db.flush()

        await sync_payment_refund_status(db, locked_payment)

        credit_note_number: str | None = None
        if refund_status == RefundStatus.PROCESSED.value and generate_credit_note:
            cn = await invoice_service.issue_credit_note_for_refund(
                db,
                redis,
                settings,
                adapters,
                booking=booking,
                payment=locked_payment,
                refund=refund,
                reason=reason,
                actor=actor,
            )
            credit_note_number = cn.number

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=actor.id if actor else None,
                type=BookingEventType.REFUND_ISSUED.value,
                from_status=booking.status,
                to_status=booking.status,
                note=f"Refund of {format_inr(amount_paise)} ({refund_status}): {reason}",
                metadata_json={
                    "refund_id": str(refund.id),
                    "razorpay_refund_id": refund.razorpay_refund_id,
                    "amount_paise": amount_paise,
                    "status": refund_status,
                    "credit_note_number": credit_note_number,
                },
            )
        )

        await audit_service.log(
            db,
            actor,
            "payment.refund_issued",
            "refund",
            refund.id,
            after={
                "booking_id": str(booking.id),
                "payment_id": str(locked_payment.id),
                "amount_paise": amount_paise,
                "status": refund_status,
                "reason": reason,
                "credit_note_number": credit_note_number,
            },
            ip=ip,
            request_id=request_id,
        )

        if notify_event is not None and refund_status == RefundStatus.PROCESSED.value:
            venue = await repository.get_venue_by_id(db, booking.venue_id)
            await notification_service.dispatch_event(
                db,
                redis,
                adapters,
                event=notify_event,
                user_id=booking.user_id,
                booking_id=booking.id,
                context={
                    "booking_ref": booking.reference,
                    "venue": venue.name if venue else "Venue",
                    "refund_amount": format_inr(amount_paise),
                    "reason": reason,
                    "invoice_number": credit_note_number or "",
                },
            )
            if venue is not None:
                try:
                    payer = (
                        await db.execute(select(User).where(User.id == booking.user_id))
                    ).scalar_one_or_none()
                    await notification_service.dispatch_role_routed_sms_alerts(
                        db,
                        adapters,
                        redis,
                        settings,
                        booking=booking,
                        venue=venue,
                        renter=payer,
                        event=notify_event,
                        status_label="Refund Issued",
                        amount_paise=amount_paise,
                    )
                except Exception:
                    logger.warning(
                        "refund_issued_staff_sms_failed",
                        booking_id=str(booking.id),
                        refund_id=str(refund.id),
                    )

        await db.flush()
        return refund

    @staticmethod
    async def issue_cancellation_refund(
        db: AsyncSession,
        redis: Redis,
        settings: Settings,
        adapters: AdapterRegistry,
        *,
        booking: Booking,
        venue: Venue | None = None,
        reason: str = "Booking cancelled",
        actor: User | None = None,
        staff_initiated: bool = False,
        institute_priority: bool = False,
        deposit_forfeited: bool = False,
    ) -> tuple[CancellationRefundBreakdown, Refund | None]:
        cfg_raw = await settings_service.get_setting_value(db, redis, "cancellation.tiers")
        target_venue = venue or await repository.get_venue_by_id(db, booking.venue_id)
        breakdown = compute_cancellation_refund(
            cancellation_config=cfg_raw,
            price_snapshot=booking.price_snapshot,
            starts_at=booking.starts_at,
            venue_override=target_venue.cancellation_override if target_venue else None,
            staff_initiated=staff_initiated,
            institute_priority=institute_priority,
            deposit_forfeited=deposit_forfeited,
        )
        if breakdown.total_refund_paise <= 0:
            return breakdown, None

        payment = await repository.get_latest_captured_payment_for_booking(db, booking.id)
        if payment is None:
            return breakdown, None

        already_refunded = await repository.sum_non_failed_refunds(db, payment.id)
        capped_amount = min(breakdown.total_refund_paise, payment.amount_paise - already_refunded)
        if capped_amount <= 0:
            return breakdown, None

        refund = await RefundService.issue(
            db,
            redis,
            settings,
            adapters,
            booking=booking,
            amount_paise=capped_amount,
            reason=reason,
            actor=actor,
            payment=payment,
            generate_credit_note=breakdown.base_refund_paise > 0,
            notify_event=NotificationEvent.REFUND_ISSUED,
        )
        return breakdown, refund
