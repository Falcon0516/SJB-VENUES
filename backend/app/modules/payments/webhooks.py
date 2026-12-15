"""Webhook-as-truth processor for Razorpay and signed local mock checkout events."""

import hashlib
import hmac
import json
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.enums import (
    BookingEventType,
    BookingStatus,
    DepositStatus,
    ErrorCode,
    NotificationEvent,
    PaymentMethod,
    PaymentStatus,
    RefundStatus,
)
from app.core.errors import AppError
from app.core.events import DomainEvent, event_bus
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingEvent
from app.core.models.payments import Deposit, Payment
from app.core.money import format_inr
from app.core.time import format_ist_display, utc_now
from app.modules.audit import service as audit_service
from app.modules.invoices import service as invoice_service
from app.modules.notifications import service as notification_service
from app.modules.payments import repository
from app.modules.payments.refunds import sync_payment_refund_status

logger = get_logger("app.modules.payments.webhooks")


def _mint_qr_pass_token(secret_key: str, booking: Booking) -> str:
    msg = f"{booking.id.hex}:{booking.reference}".encode()
    sig = hmac.new(secret_key.encode("utf-8"), msg, hashlib.sha256).hexdigest()[:16]
    return f"SJB-PASS:{booking.reference}:{sig}"


def _normalize_method(raw_method: str | None) -> str:
    if not raw_method:
        return PaymentMethod.OTHER.value
    lowered = raw_method.strip().lower()
    valid = {m.value for m in PaymentMethod}
    return lowered if lowered in valid else PaymentMethod.OTHER.value


def _extract_event_id(
    payload: dict[str, Any], raw_body: bytes, event_id_header: str | None
) -> str:
    if event_id_header and event_id_header.strip():
        return event_id_header.strip()
    if payload.get("event_id"):
        return str(payload["event_id"])
    event_name = str(payload.get("event") or "unknown")
    p_data = payload.get("payload") or {}
    entity_id = ""
    for key in ("payment", "refund", "order"):
        ent = (p_data.get(key) or {}).get("entity") or {}
        if ent.get("id"):
            entity_id = str(ent["id"])
            break
    created_at = payload.get("created_at")
    if entity_id and created_at is not None:
        return f"{event_name}:{entity_id}:{created_at}"
    body_digest = hashlib.sha256(raw_body).hexdigest()[:20]
    return f"{event_name}:{entity_id or 'body'}:{body_digest}"


def _payment_captured_event(
    *,
    booking: Booking,
    payment: Payment,
    invoice_number: str,
    rzp_pay_id: str,
) -> DomainEvent:
    """Build the canonical realtime payment.captured event for staff and renter views."""
    return DomainEvent(
        name="payment.captured",
        payload={
            "payment_id": str(payment.id),
            "booking_id": str(booking.id),
            "venue_id": str(booking.venue_id),
            "reference": booking.reference,
            "razorpay_payment_id": rzp_pay_id,
            "method": payment.method,
            "amount_paise": payment.amount_paise,
            "invoice_number": invoice_number,
        },
        actor_id=booking.user_id,
        publish_realtime=True,
    )


class WebhookService:
    """Idempotent transactional webhook handler (webhook-as-source-of-truth)."""

    @staticmethod
    async def handle_razorpay_webhook(
        db: AsyncSession,
        redis: Redis,
        settings: Settings,
        adapters: AdapterRegistry,
        *,
        raw_body: bytes,
        signature: str | None,
        event_id_header: str | None = None,
    ) -> dict[str, Any]:
        if not signature or not adapters.payment.verify_webhook_signature(
            body=raw_body, signature=signature
        ):
            raise AppError(
                ErrorCode.PAYMENT_SIGNATURE_INVALID,
                "Webhook HMAC signature verification failed.",
                status_code=status.HTTP_400_BAD_REQUEST,
            )

        try:
            payload = json.loads(raw_body.decode("utf-8"))
            if not isinstance(payload, dict):
                raise ValueError("Webhook payload must be a JSON object.")
        except (UnicodeDecodeError, json.JSONDecodeError, ValueError) as exc:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Invalid webhook JSON payload.",
                status_code=status.HTTP_400_BAD_REQUEST,
            ) from exc

        event_name = str(payload.get("event") or "")
        event_id = _extract_event_id(payload, raw_body, event_id_header)
        now = utc_now()
        body_hash = hashlib.sha256(raw_body).hexdigest()
        raw_event_key = f"webhook:razorpay:{event_id}"
        event_key = (
            raw_event_key
            if len(raw_event_key) <= 255
            else f"webhook:razorpay:sha256:{hashlib.sha256(event_id.encode('utf-8')).hexdigest()}"
        )

        claimed = await repository.try_claim_webhook_event(
            db,
            event_key=event_key,
            request_hash=body_hash,
            now=now,
        )
        if not claimed:
            return {
                "status": "duplicate",
                "event": event_name,
                "event_id": event_id,
                "processed": False,
            }

        p_data = payload.get("payload") or {}
        payment_entity = (p_data.get("payment") or {}).get("entity") or {}
        order_entity = (p_data.get("order") or {}).get("entity") or {}
        refund_entity = (p_data.get("refund") or {}).get("entity") or {}

        result: dict[str, Any] = {
            "status": "ok",
            "event": event_name,
            "event_id": event_id,
            "processed": True,
        }

        if event_name == "payment.authorized":
            order_id = str(payment_entity.get("order_id") or "")
            if order_id:
                payment = await repository.get_payment_by_order_id(db, order_id, for_update=True)
                if payment and payment.status == PaymentStatus.CREATED.value:
                    payment.status = PaymentStatus.AUTHORIZED.value
                    payment.razorpay_payment_id = str(
                        payment_entity.get("id") or payment.razorpay_payment_id or ""
                    ) or None
                    payment.method = _normalize_method(payment_entity.get("method"))
                    payment.raw_payload = {
                        **(payment.raw_payload or {}),
                        "last_webhook": event_name,
                        "payment_entity": payment_entity,
                    }
                    result["payment_status"] = payment.status

        elif event_name in ("payment.captured", "order.paid"):
            order_id = str(
                payment_entity.get("order_id") or order_entity.get("id") or ""
            )
            if not order_id:
                result["status"] = "ignored"
                result["reason"] = "missing_order_id"
                await db.commit()
                return result

            payment = await repository.get_payment_by_order_id(db, order_id, for_update=True)
            if payment is None:
                logger.warning("webhook_unknown_order", webhook_event=event_name, order_id=order_id)
                result["status"] = "ignored"
                result["reason"] = "payment_order_not_found"
                await db.commit()
                return result

            booking = await repository.get_booking_by_id(
                db, payment.booking_id, for_update=True
            )
            if booking is None:
                logger.warning(
                    "webhook_missing_booking",
                    webhook_event=event_name,
                    order_id=order_id,
                    payment_id=str(payment.id),
                )
                result["status"] = "ignored"
                result["reason"] = "booking_not_found"
                await db.commit()
                return result

            if payment.status in (
                PaymentStatus.CAPTURED.value,
                PaymentStatus.PARTIALLY_REFUNDED.value,
                PaymentStatus.REFUNDED.value,
            ):
                # Ensure invoice exists idempotently
                await invoice_service.issue_for_payment(
                    db, redis, settings, adapters, booking=booking, payment=payment
                )
                result["status"] = "already_captured"
                result["payment_status"] = payment.status
                result["booking_status"] = booking.status
                await db.commit()
                return result

            entity_order_id = str(
                payment_entity.get("order_id") or order_entity.get("id") or ""
            )
            raw_amount = (
                payment_entity.get("amount")
                if payment_entity.get("amount") is not None
                else (
                    order_entity.get("amount_paid")
                    if order_entity.get("amount_paid") is not None
                    else order_entity.get("amount")
                )
            )
            raw_currency = payment_entity.get("currency") or order_entity.get("currency")
            try:
                captured_amount = int(raw_amount) if raw_amount is not None else None
            except (TypeError, ValueError):
                captured_amount = -1
            currency_mismatch = (
                raw_currency is not None
                and str(raw_currency).strip().upper() != payment.currency.upper()
            )
            amount_mismatch = (
                captured_amount is None or captured_amount != payment.amount_paise
            )
            order_mismatch = entity_order_id != (payment.razorpay_order_id or "")
            if order_mismatch or amount_mismatch or currency_mismatch:
                logger.warning(
                    "webhook_payment_mismatch",
                    webhook_event=event_name,
                    payment_id=str(payment.id),
                    expected_amount=payment.amount_paise,
                    received_amount=captured_amount,
                )
                await audit_service.log(
                    db,
                    None,
                    "payment.amount_mismatch",
                    "payment",
                    payment.id,
                    after={
                        "booking_id": str(booking.id),
                        "expected_order_id": payment.razorpay_order_id,
                        "received_order_id": entity_order_id,
                        "expected_amount_paise": payment.amount_paise,
                        "received_amount_paise": captured_amount,
                        "expected_currency": payment.currency,
                        "received_currency": str(raw_currency) if raw_currency is not None else None,
                    },
                )
                await db.commit()
                result["status"] = "mismatch"
                result["payment_status"] = payment.status
                result["booking_status"] = booking.status
                return result

            rzp_pay_id = str(
                payment_entity.get("id") or payment.razorpay_payment_id or f"pay_{order_id}"
            )
            payment.status = PaymentStatus.CAPTURED.value
            payment.razorpay_payment_id = rzp_pay_id
            payment.method = _normalize_method(payment_entity.get("method"))
            payment.captured_at = now
            payment.raw_payload = {
                **(payment.raw_payload or {}),
                "last_webhook": event_name,
                "payment_entity": payment_entity,
                "order_entity": order_entity,
            }

            venue = await repository.get_venue_by_id(db, booking.venue_id)
            venue_name = venue.name if venue else "Campus Venue"

            if booking.status in (
                BookingStatus.APPROVED.value,
                BookingStatus.PAYMENT_PENDING.value,
            ):
                prev_booking_status = booking.status
                booking.status = BookingStatus.CONFIRMED.value
                booking.confirmed_at = now
                booking.version += 1

                details = dict(booking.event_details or {})
                if not details.get("pass_token"):
                    details["pass_token"] = _mint_qr_pass_token(settings.secret_key, booking)
                if not details.get("stock_committed"):
                    committed_ids = await repository.commit_booking_addon_stock(db, booking.id)
                    details["stock_committed"] = True
                    details["committed_addon_ids"] = [str(aid) for aid in committed_ids]
                booking.event_details = details

                deposit_paise = invoice_service.extract_deposit_paise(booking.price_snapshot)
                existing_deposit = await repository.get_deposit_by_booking_id(db, booking.id)
                if deposit_paise > 0 and existing_deposit is None:
                    db.add(
                        Deposit(
                            booking_id=booking.id,
                            amount_paise=deposit_paise,
                            status=DepositStatus.HELD.value,
                        )
                    )

                db.add(
                    BookingEvent(
                        booking_id=booking.id,
                        actor_id=booking.user_id,
                        type=BookingEventType.PAYMENT_CAPTURED.value,
                        from_status=prev_booking_status,
                        to_status=BookingStatus.CONFIRMED.value,
                        note=f"Payment of {format_inr(payment.amount_paise)} captured ({payment.method}).",
                        metadata_json={
                            "payment_id": str(payment.id),
                            "razorpay_payment_id": rzp_pay_id,
                            "amount_paise": payment.amount_paise,
                        },
                    )
                )
                db.add(
                    BookingEvent(
                        booking_id=booking.id,
                        actor_id=booking.user_id,
                        type=BookingEventType.CONFIRMED.value,
                        from_status=prev_booking_status,
                        to_status=BookingStatus.CONFIRMED.value,
                        note="Booking confirmed upon payment capture.",
                        metadata_json={"pass_token": details["pass_token"]},
                    )
                )

                await audit_service.log(
                    db,
                    None,
                    "payment.captured",
                    "payment",
                    payment.id,
                    after={
                        "booking_id": str(booking.id),
                        "amount_paise": payment.amount_paise,
                        "razorpay_payment_id": rzp_pay_id,
                        "method": payment.method,
                    },
                )
                await audit_service.log(
                    db,
                    None,
                    "booking.confirmed",
                    "booking",
                    booking.id,
                    after={
                        "status": BookingStatus.CONFIRMED.value,
                        "pass_token": details["pass_token"],
                    },
                )

                invoice = await invoice_service.issue_for_payment(
                    db, redis, settings, adapters, booking=booking, payment=payment
                )
                _inv_num, pdf_bytes = await invoice_service.get_invoice_pdf_bytes(
                    db, settings, adapters, invoice_id=invoice.id
                )

                notif_ctx = {
                    "booking_ref": booking.reference,
                    "venue": venue_name,
                    "date": format_ist_display(booking.starts_at),
                    "amount": format_inr(payment.amount_paise),
                    "invoice_number": invoice.number,
                    "invoice_url": f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}/bookings/{booking.id}/invoice",
                }
                await notification_service.dispatch_event(
                    db,
                    redis,
                    adapters,
                    event=NotificationEvent.PAYMENT_RECEIVED,
                    user_id=booking.user_id,
                    booking_id=booking.id,
                    context=notif_ctx,
                )
                await notification_service.dispatch_event(
                    db,
                    redis,
                    adapters,
                    event=NotificationEvent.INVOICE_READY,
                    user_id=booking.user_id,
                    booking_id=booking.id,
                    context=notif_ctx,
                    attachments=[(f"{invoice.number.replace('/', '_')}.pdf", pdf_bytes, "application/pdf")],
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
                            event=NotificationEvent.PAYMENT_RECEIVED,
                            status_label="Payment Received",
                            amount_paise=payment.amount_paise,
                        )
                    except Exception:
                        logger.warning(
                            "payment_captured_staff_sms_failed",
                            booking_id=str(booking.id),
                            payment_id=str(payment.id),
                        )

                await db.commit()

                await event_bus.publish(
                    DomainEvent(
                        name="booking.confirmed",
                        payload={
                            "booking_id": str(booking.id),
                            "reference": booking.reference,
                            "payment_id": str(payment.id),
                            "invoice_number": invoice.number,
                            "amount_paise": payment.amount_paise,
                        },
                        actor_id=booking.user_id,
                        publish_realtime=True,
                    )
                )
                await event_bus.publish(
                    _payment_captured_event(
                        booking=booking,
                        payment=payment,
                        invoice_number=invoice.number,
                        rzp_pay_id=rzp_pay_id,
                    )
                )
                result["payment_status"] = payment.status
                result["booking_status"] = booking.status
                result["invoice_number"] = invoice.number
                return result

            if booking.status == BookingStatus.CONFIRMED.value:
                # Additional balance capture (e.g., reschedule balance) on an already-confirmed booking
                db.add(
                    BookingEvent(
                        booking_id=booking.id,
                        actor_id=booking.user_id,
                        type=BookingEventType.PAYMENT_CAPTURED.value,
                        from_status=booking.status,
                        to_status=booking.status,
                        note=f"Additional payment of {format_inr(payment.amount_paise)} captured ({payment.method}).",
                        metadata_json={
                            "payment_id": str(payment.id),
                            "razorpay_payment_id": rzp_pay_id,
                            "amount_paise": payment.amount_paise,
                        },
                    )
                )
                await audit_service.log(
                    db,
                    None,
                    "payment.captured",
                    "payment",
                    payment.id,
                    after={
                        "booking_id": str(booking.id),
                        "amount_paise": payment.amount_paise,
                        "razorpay_payment_id": rzp_pay_id,
                        "method": payment.method,
                    },
                )
                invoice = await invoice_service.issue_for_payment(
                    db, redis, settings, adapters, booking=booking, payment=payment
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
                            event=NotificationEvent.PAYMENT_RECEIVED,
                            status_label="Balance Payment Received",
                            amount_paise=payment.amount_paise,
                        )
                    except Exception:
                        logger.warning(
                            "balance_payment_staff_sms_failed",
                            booking_id=str(booking.id),
                            payment_id=str(payment.id),
                        )
                await db.commit()
                await event_bus.publish(
                    _payment_captured_event(
                        booking=booking,
                        payment=payment,
                        invoice_number=invoice.number,
                        rzp_pay_id=rzp_pay_id,
                    )
                )
                result["payment_status"] = payment.status
                result["booking_status"] = booking.status
                result["invoice_number"] = invoice.number
                return result

            # Late payment captured after terminal cancellation/expiry: record safely
            db.add(
                BookingEvent(
                    booking_id=booking.id,
                    actor_id=None,
                    type=BookingEventType.PAYMENT_CAPTURED.value,
                    from_status=booking.status,
                    to_status=booking.status,
                    note="Late payment captured after booking reached terminal status; review for refund.",
                    metadata_json={
                        "payment_id": str(payment.id),
                        "razorpay_payment_id": rzp_pay_id,
                        "late_capture": True,
                    },
                )
            )
            await audit_service.log(
                db,
                None,
                "payment.captured_late_terminal",
                "payment",
                payment.id,
                after={"booking_status": booking.status, "amount_paise": payment.amount_paise},
            )
            result["payment_status"] = payment.status
            result["booking_status"] = booking.status

        elif event_name == "payment.failed":
            order_id = str(payment_entity.get("order_id") or "")
            if order_id:
                payment = await repository.get_payment_by_order_id(db, order_id, for_update=True)
                if payment is not None:
                    booking = await repository.get_booking_by_id(db, payment.booking_id)
                    # Out-of-order guard: never downgrade an already-captured payment
                    if payment.status in (
                        PaymentStatus.CAPTURED.value,
                        PaymentStatus.PARTIALLY_REFUNDED.value,
                        PaymentStatus.REFUNDED.value,
                    ):
                        result["status"] = "ignored_out_of_order"
                        result["payment_status"] = payment.status
                        result["booking_status"] = booking.status if booking else None
                        await db.commit()
                        return result

                    payment.status = PaymentStatus.FAILED.value
                    payment.razorpay_payment_id = str(
                        payment_entity.get("id") or payment.razorpay_payment_id or ""
                    ) or None
                    payment.raw_payload = {
                        **(payment.raw_payload or {}),
                        "last_webhook": event_name,
                        "payment_entity": payment_entity,
                    }
                    reason = str(
                        payment_entity.get("error_description")
                        or payment_entity.get("error_reason")
                        or "Payment was not authorised."
                    )
                    if booking is not None:
                        venue = await repository.get_venue_by_id(db, booking.venue_id)
                        db.add(
                            BookingEvent(
                                booking_id=booking.id,
                                actor_id=booking.user_id,
                                type=BookingEventType.PAYMENT_FAILED.value,
                                from_status=booking.status,
                                to_status=booking.status,
                                note=f"Payment attempt failed: {reason}",
                                metadata_json={"payment_id": str(payment.id)},
                            )
                        )
                        deadline_dt = booking.payment_deadline or booking.hold_expires_at
                        await notification_service.dispatch_event(
                            db,
                            redis,
                            adapters,
                            event=NotificationEvent.PAYMENT_FAILED,
                            user_id=booking.user_id,
                            booking_id=booking.id,
                            context={
                                "booking_ref": booking.reference,
                                "venue": venue.name if venue else "Venue",
                                "amount": format_inr(payment.amount_paise),
                                "deadline": format_ist_display(deadline_dt) if deadline_dt else "the payment deadline",
                                "pay_link": f"{settings.public_base_url.rstrip('/')}/bookings/{booking.id}/pay",
                                "reason": reason,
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
                                    event=NotificationEvent.PAYMENT_FAILED,
                                    status_label="Payment Failed",
                                    amount_paise=payment.amount_paise,
                                )
                            except Exception:
                                logger.warning(
                                    "payment_failed_staff_sms_failed",
                                    booking_id=str(booking.id),
                                    payment_id=str(payment.id),
                                )
                    await audit_service.log(
                        db,
                        None,
                        "payment.failed",
                        "payment",
                        payment.id,
                        after={"reason": reason},
                    )
                    result["payment_status"] = payment.status
                    result["booking_status"] = booking.status if booking else None

        elif event_name == "refund.processed":
            rzp_refund_id = str(refund_entity.get("id") or "")
            if rzp_refund_id:
                refund = await repository.get_refund_by_provider_id(
                    db, rzp_refund_id, for_update=True
                )
                if refund is not None and refund.status != RefundStatus.PROCESSED.value:
                    refund.status = RefundStatus.PROCESSED.value
                    refund.processed_at = now
                    payment = await repository.get_payment_by_id(
                        db, refund.payment_id, for_update=True
                    )
                    booking = await repository.get_booking_by_id(db, refund.booking_id)
                    if payment is not None:
                        await sync_payment_refund_status(db, payment)
                    deposit = await repository.get_deposit_by_booking_id(db, refund.booking_id)
                    is_deposit_refund = deposit is not None and deposit.refund_id == refund.id
                    if booking is not None and payment is not None and not is_deposit_refund:
                        await invoice_service.issue_credit_note_for_refund(
                            db,
                            redis,
                            settings,
                            adapters,
                            booking=booking,
                            payment=payment,
                            refund=refund,
                            reason=refund.reason,
                        )
                    await audit_service.log(
                        db,
                        None,
                        "payment.refund_processed",
                        "refund",
                        refund.id,
                        after={"razorpay_refund_id": rzp_refund_id, "amount_paise": refund.amount_paise},
                    )
                    result["refund_status"] = refund.status

        elif event_name == "refund.failed":
            rzp_refund_id = str(refund_entity.get("id") or "")
            if rzp_refund_id:
                refund = await repository.get_refund_by_provider_id(
                    db, rzp_refund_id, for_update=True
                )
                if refund is not None and refund.status != RefundStatus.PROCESSED.value:
                    refund.status = RefundStatus.FAILED.value
                    payment = await repository.get_payment_by_id(
                        db, refund.payment_id, for_update=True
                    )
                    if payment is not None:
                        await sync_payment_refund_status(db, payment)
                    await audit_service.log(
                        db,
                        None,
                        "payment.refund_failed",
                        "refund",
                        refund.id,
                        after={"razorpay_refund_id": rzp_refund_id},
                    )
                    result["refund_status"] = refund.status

        await db.commit()
        return result
