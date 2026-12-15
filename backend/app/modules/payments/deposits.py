"""Security deposit due-queue, itemised deduction release, and forfeit lifecycle."""

import uuid
from datetime import datetime, timedelta

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.enums import (
    BookingEventType,
    DepositStatus,
    ErrorCode,
    NotificationEvent,
)
from app.core.errors import AppError
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.bookings import BookingEvent
from app.core.models.payments import Deposit
from app.core.money import format_inr
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.time import ensure_utc, utc_now
from app.modules.audit import service as audit_service
from app.modules.notifications import service as notification_service
from app.modules.payments import repository
from app.modules.payments.refunds import RefundService
from app.modules.payments.schemas import DepositDeductionItem, DepositRead
from app.modules.settings import service as settings_service

logger = get_logger("app.modules.payments.deposits")


def _to_deposit_read(
    deposit: Deposit,
    *,
    booking_ref: str | None = None,
    venue_name: str | None = None,
    renter_name: str | None = None,
    event_ends_at: datetime | None = None,
    release_after_hours: int = 72,
    now: datetime | None = None,
) -> DepositRead:
    ref_now = now or utc_now()
    eligible_at: datetime | None = None
    is_due = False
    if event_ends_at is not None:
        eligible_at = ensure_utc(event_ends_at) + timedelta(hours=release_after_hours)
        is_due = deposit.status == DepositStatus.HELD.value and ref_now >= eligible_at

    return DepositRead(
        id=deposit.id,
        booking_id=deposit.booking_id,
        booking_reference=booking_ref,
        venue_name=venue_name,
        renter_name=renter_name,
        event_ends_at=event_ends_at,
        eligible_at=eligible_at,
        is_due=is_due,
        amount_paise=deposit.amount_paise,
        status=deposit.status,
        released_amount_paise=deposit.released_amount_paise,
        deductions=list(deposit.deductions or []),
        released_by=deposit.released_by,
        released_at=deposit.released_at,
        refund_id=deposit.refund_id,
        created_at=deposit.created_at,
    )


class DepositService:
    """Finance workflow for reviewing due security deposits, deductions, release, and forfeit."""

    @staticmethod
    async def list_due(
        db: AsyncSession,
        redis: Redis,
        *,
        include_all_held: bool = False,
        cursor: str | None = None,
        limit: int = 20,
    ) -> CursorPage[DepositRead]:
        policy = await settings_service.get_setting_value(db, redis, "deposit.policy")
        release_after_hours = int(policy.get("release_after_hours", 72))

        cursor_created_at: datetime | None = None
        cursor_id: uuid.UUID | None = None
        decoded = decode_cursor(cursor)
        if decoded:
            cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
            cursor_id = uuid.UUID(str(decoded["id"]))

        now = utc_now()
        rows = await repository.list_due_deposits(
            db,
            now=now,
            release_after_hours=release_after_hours,
            include_all_held=include_all_held,
            cursor_created_at=cursor_created_at,
            cursor_id=cursor_id,
            limit=limit,
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        next_cursor: str | None = None
        if has_more and page_rows:
            last_dep = page_rows[-1][0]
            next_cursor = encode_cursor(
                {"created_at": last_dep.created_at.isoformat(), "id": str(last_dep.id)}
            )

        items = [
            _to_deposit_read(
                dep,
                booking_ref=booking.reference,
                venue_name=venue.name,
                renter_name=user.name,
                event_ends_at=booking.ends_at,
                release_after_hours=release_after_hours,
                now=now,
            )
            for dep, booking, venue, user in page_rows
        ]
        return CursorPage[DepositRead](items=items, next_cursor=next_cursor)

    @staticmethod
    async def release(
        db: AsyncSession,
        redis: Redis,
        settings: Settings,
        adapters: AdapterRegistry,
        *,
        deposit_id: uuid.UUID,
        actor: User,
        deductions: list[DepositDeductionItem],
        notes: str | None = None,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> DepositRead:
        deposit = await repository.get_deposit_by_id(db, deposit_id, for_update=True)
        if deposit is None:
            raise AppError(ErrorCode.NOT_FOUND, "Deposit record not found.", status_code=404)

        if deposit.status != DepositStatus.HELD.value:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                f"Deposit in status '{deposit.status}' cannot be released.",
                status_code=status.HTTP_409_CONFLICT,
            )

        policy = await settings_service.get_setting_value(db, redis, "deposit.policy")
        allow_deductions = bool(policy.get("allow_deductions", True))
        if deductions and not allow_deductions:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                "Deposit deductions are disabled by current deposit policy.",
                status_code=status.HTTP_409_CONFLICT,
            )

        total_deductions = sum(d.amount_paise for d in deductions)
        if total_deductions > deposit.amount_paise:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                "Total deductions cannot exceed held security deposit.",
                details={
                    "deposit_paise": deposit.amount_paise,
                    "deductions_paise": total_deductions,
                },
                status_code=status.HTTP_409_CONFLICT,
            )

        booking = await repository.get_booking_by_id(db, deposit.booking_id, for_update=True)
        if booking is None:
            raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
        venue = await repository.get_venue_by_id(db, booking.venue_id)

        release_amount = deposit.amount_paise - total_deductions
        deduction_dicts = [d.model_dump() for d in deductions]
        deductions_summary = "; ".join(
            f"{d.reason} ({format_inr(d.amount_paise)})" for d in deductions
        )

        refund_id: uuid.UUID | None = None
        if release_amount > 0:
            reason_str = (
                f"Security deposit release ({notes})"
                if notes
                else (
                    f"Security deposit release after deductions: {deductions_summary}"
                    if deductions
                    else "Full security deposit release"
                )
            )
            refund = await RefundService.issue(
                db,
                redis,
                settings,
                adapters,
                booking=booking,
                amount_paise=release_amount,
                reason=reason_str,
                actor=actor,
                generate_credit_note=False,
                notify_event=None,
                ip=ip,
                request_id=request_id,
            )
            refund_id = refund.id

        now = utc_now()
        deposit.released_amount_paise = release_amount
        deposit.deductions = deduction_dicts
        deposit.released_by = actor.id
        deposit.released_at = now
        deposit.refund_id = refund_id
        if release_amount == 0:
            deposit.status = DepositStatus.FORFEITED.value
        elif total_deductions > 0:
            deposit.status = DepositStatus.PARTIALLY_RELEASED.value
        else:
            deposit.status = DepositStatus.RELEASED.value

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=actor.id,
                type=BookingEventType.DEPOSIT_RELEASED.value,
                from_status=booking.status,
                to_status=booking.status,
                note=(
                    f"Deposit settled: released {format_inr(release_amount)}"
                    + (f", deductions: {deductions_summary}" if deductions_summary else "")
                ),
                metadata_json={
                    "deposit_id": str(deposit.id),
                    "status": deposit.status,
                    "released_amount_paise": release_amount,
                    "deductions": deduction_dicts,
                    "refund_id": str(refund_id) if refund_id else None,
                },
            )
        )

        await audit_service.log(
            db,
            actor,
            "deposit.released",
            "deposit",
            deposit.id,
            before={"status": DepositStatus.HELD.value, "amount_paise": deposit.amount_paise},
            after={
                "status": deposit.status,
                "released_amount_paise": release_amount,
                "deductions": deduction_dicts,
                "refund_id": str(refund_id) if refund_id else None,
            },
            ip=ip,
            request_id=request_id,
        )

        await notification_service.dispatch_event(
            db,
            redis,
            adapters,
            event=NotificationEvent.DEPOSIT_RELEASED,
            user_id=booking.user_id,
            booking_id=booking.id,
            context={
                "booking_ref": booking.reference,
                "venue": venue.name if venue else "Venue",
                "deposit_amount": format_inr(deposit.amount_paise),
                "refund_amount": format_inr(release_amount),
                "deductions_summary": deductions_summary,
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
                    event=NotificationEvent.DEPOSIT_RELEASED,
                    status_label="Deposit Released" if release_amount > 0 else "Deposit Forfeited",
                    amount_paise=release_amount,
                )
            except Exception:
                logger.warning(
                    "deposit_released_staff_sms_failed",
                    booking_id=str(booking.id),
                    deposit_id=str(deposit.id),
                )

        await db.commit()
        await db.refresh(deposit)
        return _to_deposit_read(
            deposit,
            booking_ref=booking.reference,
            venue_name=venue.name if venue else None,
            event_ends_at=booking.ends_at,
            release_after_hours=int(policy.get("release_after_hours", 72)),
            now=now,
        )

    @staticmethod
    async def forfeit(
        db: AsyncSession,
        redis: Redis,
        adapters: AdapterRegistry,
        *,
        deposit_id: uuid.UUID,
        actor: User,
        reason: str,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> DepositRead:
        deposit = await repository.get_deposit_by_id(db, deposit_id, for_update=True)
        if deposit is None:
            raise AppError(ErrorCode.NOT_FOUND, "Deposit record not found.", status_code=404)
        if deposit.status != DepositStatus.HELD.value:
            raise AppError(
                ErrorCode.REFUND_NOT_ALLOWED,
                f"Deposit in status '{deposit.status}' cannot be forfeited.",
                status_code=status.HTTP_409_CONFLICT,
            )

        booking = await repository.get_booking_by_id(db, deposit.booking_id)
        if booking is None:
            raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
        venue = await repository.get_venue_by_id(db, booking.venue_id)

        now = utc_now()
        deductions = [{"reason": reason, "amount_paise": deposit.amount_paise}]
        deposit.status = DepositStatus.FORFEITED.value
        deposit.released_amount_paise = 0
        deposit.deductions = deductions
        deposit.released_by = actor.id
        deposit.released_at = now

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=actor.id,
                type=BookingEventType.DEPOSIT_RELEASED.value,
                from_status=booking.status,
                to_status=booking.status,
                note=f"Security deposit forfeited: {reason}",
                metadata_json={
                    "deposit_id": str(deposit.id),
                    "status": deposit.status,
                    "forfeited": True,
                    "reason": reason,
                },
            )
        )

        await audit_service.log(
            db,
            actor,
            "deposit.forfeited",
            "deposit",
            deposit.id,
            before={"status": DepositStatus.HELD.value, "amount_paise": deposit.amount_paise},
            after={"status": DepositStatus.FORFEITED.value, "reason": reason},
            ip=ip,
            request_id=request_id,
        )

        await notification_service.dispatch_event(
            db,
            redis,
            adapters,
            event=NotificationEvent.DEPOSIT_RELEASED,
            user_id=booking.user_id,
            booking_id=booking.id,
            context={
                "booking_ref": booking.reference,
                "venue": venue.name if venue else "Venue",
                "deposit_amount": format_inr(deposit.amount_paise),
                "refund_amount": format_inr(0),
                "deductions_summary": f"Full forfeiture: {reason}",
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
                    None,
                    booking=booking,
                    venue=venue,
                    renter=payer,
                    event=NotificationEvent.DEPOSIT_RELEASED,
                    status_label="Deposit Forfeited",
                    amount_paise=deposit.amount_paise,
                )
            except Exception:
                logger.warning(
                    "deposit_forfeited_staff_sms_failed",
                    booking_id=str(booking.id),
                    deposit_id=str(deposit.id),
                )

        await db.commit()
        await db.refresh(deposit)
        return _to_deposit_read(
            deposit,
            booking_ref=booking.reference,
            venue_name=venue.name if venue else None,
            event_ends_at=booking.ends_at,
            now=now,
        )
