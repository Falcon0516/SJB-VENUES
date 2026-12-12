"""Payments service: order creation with idempotency, client verification, mock checkout, and queries."""

import hashlib
import hmac
import json
import secrets
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

from fastapi import status
from jinja2 import Environment, FileSystemLoader, select_autoescape
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.payment_provider import MockPaymentProvider
from app.adapters.registry import AdapterRegistry
from app.core.config import Settings, get_settings
from app.core.enums import (
    AppEnv,
    BookingEventType,
    BookingStatus,
    ErrorCode,
    PaymentProviderType,
    PaymentStatus,
)
from app.core.errors import AppError
from app.core.idempotency import IdempotencyStore, compute_request_hash
from app.core.logging import get_logger
from app.core.models.auth import User
from app.core.models.bookings import Booking, BookingEvent
from app.core.models.payments import Payment, Refund
from app.core.money import format_inr
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.core.redis import get_redis_client
from app.core.time import utc_now
from app.modules.audit import service as audit_service
from app.modules.payments import reconcile, repository
from app.modules.payments.refunds import RefundService
from app.modules.payments.schemas import (
    CheckoutPayload,
    CreateOrderResponse,
    MePaymentHistoryItem,
    MockCheckoutCompleteResponse,
    PaymentRead,
    RefundRead,
    VerifyPaymentResponse,
)
from app.modules.payments.webhooks import WebhookService

logger = get_logger("app.modules.payments.service")
TEMPLATES_DIR = Path(__file__).resolve().parents[2] / "templates"


def _compute_due_amount_paise(booking: Booking, already_captured_paise: int) -> int:
    snap = booking.price_snapshot or {}
    reschedule_due = int(snap.get("reschedule_balance_due_paise") or 0)
    if already_captured_paise > 0 and reschedule_due > 0:
        return reschedule_due
    target_total = int(snap.get("grand_total_paise") or snap.get("total_paise") or booking.total_paise)
    return max(0, target_total - already_captured_paise)


async def issue_refund(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    booking_id: uuid.UUID,
    amount_paise: int,
    reason: str,
    initiated_by: uuid.UUID | None = None,
    redis: Redis | None = None,
    settings: Settings | None = None,
) -> Refund | None:
    """Compatibility helper invoked by bookings cancellation flow to issue a refund + credit note."""
    booking = await repository.get_booking_by_id(db, booking_id)
    if booking is None:
        return None
    payment = await repository.get_latest_captured_payment_for_booking(db, booking_id)
    if payment is None:
        return None
    actor: User | None = None
    if initiated_by is not None:
        from sqlalchemy import select

        actor = (
            await db.execute(select(User).where(User.id == initiated_by))
        ).scalar_one_or_none()
    target_redis = redis or get_redis_client()
    target_settings = settings or get_settings()
    return await RefundService.issue(
        db,
        target_redis,
        target_settings,
        adapters,
        booking=booking,
        amount_paise=amount_paise,
        reason=reason,
        actor=actor,
        payment=payment,
        generate_credit_note=True,
    )


async def create_payment_order(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    user: User,
    booking_id: uuid.UUID,
    idempotency_key: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> CreateOrderResponse:
    """Create a payment order from authoritative server price snapshot with optional Idempotency-Key."""
    idem_store = IdempotencyStore(redis)
    route_path = f"{settings.api_prefix}/payments/orders"
    req_hash = compute_request_hash(
        "POST", route_path, str(user.id), {"booking_id": str(booking_id)}
    )
    lock_acquired = False

    if idempotency_key:
        cached = await idem_store.lookup(
            actor_scope=str(user.id),
            path=route_path,
            key=idempotency_key,
            request_hash=req_hash,
        )
        if cached is not None:
            return CreateOrderResponse.model_validate(cached.response_body)
        lock_acquired = await idem_store.acquire_lock(
            actor_scope=str(user.id), path=route_path, key=idempotency_key
        )
        if not lock_acquired:
            raise AppError(
                ErrorCode.CONFLICT,
                "A payment order request with this Idempotency-Key is currently in progress.",
                status_code=status.HTTP_409_CONFLICT,
            )

    try:
        booking = await repository.get_booking_by_id(db, booking_id, for_update=True)
        if booking is None:
            raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
        if booking.user_id != user.id:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "You can only pay for your own bookings.",
                status_code=status.HTTP_403_FORBIDDEN,
            )

        if booking.status not in {
            BookingStatus.APPROVED.value,
            BookingStatus.PAYMENT_PENDING.value,
        }:
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                f"Booking in status '{booking.status}' is not eligible for payment.",
                status_code=status.HTTP_409_CONFLICT,
            )

        now = utc_now()
        if (
            booking.status == BookingStatus.APPROVED.value
            and booking.payment_deadline is not None
            and now > booking.payment_deadline
        ):
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                "Payment deadline for this booking has expired.",
                status_code=status.HTTP_409_CONFLICT,
            )
        if (
            booking.status == BookingStatus.PAYMENT_PENDING.value
            and booking.hold_expires_at is not None
            and now > booking.hold_expires_at
        ):
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                "Instant booking hold has expired.",
                status_code=status.HTTP_409_CONFLICT,
            )

        if booking.conditions and booking.conditions_acknowledged_at is None:
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                "Please acknowledge the approval conditions before paying.",
                status_code=status.HTTP_409_CONFLICT,
            )

        already_captured = await repository.sum_captured_paise_for_booking(db, booking.id)
        amount_paise = _compute_due_amount_paise(booking, already_captured)
        if amount_paise <= 0:
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                "No remaining balance due for this booking.",
                status_code=status.HTTP_409_CONFLICT,
            )

        provider_order = await adapters.payment.create_order(
            amount_paise=amount_paise,
            currency="INR",
            receipt=booking.reference,
            notes={
                "booking_id": str(booking.id),
                "booking_ref": booking.reference,
                "env": settings.app_env.value,
            },
        )

        payment = Payment(
            booking_id=booking.id,
            provider=provider_order.provider,
            razorpay_order_id=provider_order.order_id,
            amount_paise=provider_order.amount_paise,
            currency=provider_order.currency,
            status=PaymentStatus.CREATED.value,
            receipt=provider_order.receipt,
            raw_payload={"order": provider_order.raw},
        )
        db.add(payment)
        await db.flush()

        db.add(
            BookingEvent(
                booking_id=booking.id,
                actor_id=user.id,
                type=BookingEventType.PAYMENT_INITIATED.value,
                from_status=booking.status,
                to_status=booking.status,
                note=f"Payment order {provider_order.order_id} created for {format_inr(amount_paise)}.",
                metadata_json={"payment_id": str(payment.id), "order_id": provider_order.order_id},
            )
        )

        await audit_service.log(
            db,
            user,
            "payment.order_created",
            "payment",
            payment.id,
            after={
                "booking_id": str(booking.id),
                "order_id": provider_order.order_id,
                "amount_paise": amount_paise,
                "provider": provider_order.provider,
            },
            ip=ip,
            request_id=request_id,
        )
        await db.commit()
        await db.refresh(payment)

        checkout_url: str | None = None
        if provider_order.provider == PaymentProviderType.MOCK.value:
            checkout_url = (
                f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}"
                f"/dev/mock-checkout/{provider_order.order_id}"
            )

        response = CreateOrderResponse(
            payment_id=payment.id,
            booking_id=booking.id,
            status=payment.status,
            checkout=CheckoutPayload(
                provider=provider_order.provider,
                order_id=provider_order.order_id,
                key_id=settings.razorpay_key_id,
                amount_paise=provider_order.amount_paise,
                currency=provider_order.currency,
                receipt=provider_order.receipt,
                checkout_url=checkout_url,
                prefill={
                    "name": user.name,
                    "email": user.email,
                    "contact": user.phone,
                },
            ),
        )
        if idempotency_key:
            await idem_store.store(
                actor_scope=str(user.id),
                path=route_path,
                key=idempotency_key,
                request_hash=req_hash,
                status_code=200,
                response_body=response.model_dump(mode="json"),
            )
        return response
    finally:
        if idempotency_key and lock_acquired:
            await idem_store.release_lock(
                actor_scope=str(user.id), path=route_path, key=idempotency_key
            )


async def _try_demo_verify_fallback(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    payment: Payment,
    booking: Booking,
    razorpay_payment_id: str,
) -> None:
    """When explicitly enabled in non-prod Test Mode, pull-verify capture via webhook handler."""
    try:
        fetched = await reconcile.fetch_provider_payment(adapters.payment, payment)
    except Exception as exc:
        logger.warning(
            "payments.verify_fallback.fetch_failed",
            payment_id=str(payment.id),
            error_type=type(exc).__name__,
        )
        return

    provider_status = str(fetched.get("status") or "").lower()
    if provider_status != "captured":
        logger.info(
            "payments.verify_fallback.not_captured",
            payment_id=str(payment.id),
            provider_status=provider_status,
        )
        return

    fetched_order_id = str(fetched.get("order_id") or "")
    try:
        fetched_amount = int(fetched.get("amount"))  # type: ignore[arg-type]
    except (TypeError, ValueError):
        fetched_amount = -1
    fetched_currency = fetched.get("currency")

    if (
        fetched_order_id != (payment.razorpay_order_id or "")
        or fetched_amount != payment.amount_paise
        or (fetched_currency is not None and str(fetched_currency) != payment.currency)
    ):
        logger.warning(
            "payments.verify_fallback.mismatch",
            payment_id=str(payment.id),
            expected_amount=payment.amount_paise,
            fetched_amount=fetched_amount,
        )
        return

    event_payload: dict[str, Any] = {
        "entity": "event",
        "account_id": "acc_demo_fallback",
        "event": "payment.captured",
        "contains": ["payment"],
        "payload": {
            "payment": {
                "entity": {
                    "id": str(fetched.get("id") or razorpay_payment_id),
                    "order_id": payment.razorpay_order_id,
                    "amount": payment.amount_paise,
                    "currency": payment.currency,
                    "status": "captured",
                    "method": fetched.get("method") or "card",
                }
            }
        },
        "created_at": int(utc_now().timestamp()),
    }
    raw_body = json.dumps(event_payload, separators=(",", ":")).encode("utf-8")
    webhook_secret = (
        getattr(adapters.payment, "webhook_secret", None)
        or settings.razorpay_webhook_secret
    )
    signature = hmac.new(
        webhook_secret.encode("utf-8"),
        raw_body,
        hashlib.sha256,
    ).hexdigest()

    await WebhookService.handle_razorpay_webhook(
        db,
        redis,
        settings,
        adapters,
        raw_body=raw_body,
        signature=signature,
        event_id_header=f"verify-fallback:{razorpay_payment_id}",
    )
    await db.refresh(payment)
    await db.refresh(booking)


async def verify_client_callback(
    db: AsyncSession,
    adapters: AdapterRegistry,
    *,
    settings: Settings | None = None,
    redis: Redis | None = None,
    user: User,
    order_id: str,
    payment_id: str,
    signature: str,
) -> VerifyPaymentResponse:
    """Verify Checkout HMAC signature without marking paid unless demo fallback is enabled."""
    target_settings = settings or get_settings()
    payment = await repository.get_payment_by_order_id(db, order_id, for_update=True)
    if payment is None:
        raise AppError(ErrorCode.NOT_FOUND, "Payment order not found.", status_code=404)

    booking = await repository.get_booking_by_id(db, payment.booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)
    if booking.user_id != user.id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You do not have permission to verify this payment.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    is_mock_shortcircuit = (
        target_settings.app_env == AppEnv.LOCAL
        and payment.provider == PaymentProviderType.MOCK.value
        and signature == "mock_ok"
    )
    if not is_mock_shortcircuit:
        valid = adapters.payment.verify_payment_signature(
            order_id=order_id,
            payment_id=payment_id,
            signature=signature,
        )
        if not valid:
            raise AppError(
                ErrorCode.PAYMENT_SIGNATURE_INVALID,
                "Payment signature verification failed.",
                status_code=status.HTTP_400_BAD_REQUEST,
            )

    # Do NOT mark captured here; webhook is the source of truth!
    if payment.status in (
        PaymentStatus.CREATED.value,
        PaymentStatus.AUTHORIZED.value,
        PaymentStatus.FAILED.value,
    ):
        if not payment.razorpay_payment_id or payment.razorpay_payment_id != payment_id:
            payment.razorpay_payment_id = payment_id
        await db.commit()

    if (
        target_settings.effective_demo_verify_fallback
        and payment.status
        not in (
            PaymentStatus.CAPTURED.value,
            PaymentStatus.PARTIALLY_REFUNDED.value,
            PaymentStatus.REFUNDED.value,
        )
    ):
        await _try_demo_verify_fallback(
            db,
            redis or get_redis_client(),
            target_settings,
            adapters,
            payment=payment,
            booking=booking,
            razorpay_payment_id=payment_id,
        )

    client_status = (
        "captured"
        if payment.status
        in (
            PaymentStatus.CAPTURED.value,
            PaymentStatus.PARTIALLY_REFUNDED.value,
            PaymentStatus.REFUNDED.value,
        )
        else "processing"
    )
    return VerifyPaymentResponse(
        payment_id=payment.id,
        booking_id=booking.id,
        status=client_status,
        booking_status=booking.status,
        signature_verified=True,
    )


async def get_payment_detail(
    db: AsyncSession,
    *,
    payment_id: uuid.UUID,
    user: User,
    allow_any: bool = False,
) -> PaymentRead:
    payment = await repository.get_payment_by_id(db, payment_id)
    if payment is None:
        raise AppError(ErrorCode.NOT_FOUND, "Payment not found.", status_code=404)
    booking = await repository.get_booking_by_id(db, payment.booking_id)
    if not allow_any and (booking is None or booking.user_id != user.id):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You do not have permission to view this payment.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    refunds = await repository.list_refunds_for_payment(db, payment.id)
    return PaymentRead(
        id=payment.id,
        booking_id=payment.booking_id,
        provider=payment.provider,
        razorpay_order_id=payment.razorpay_order_id,
        razorpay_payment_id=payment.razorpay_payment_id,
        amount_paise=payment.amount_paise,
        currency=payment.currency,
        status=payment.status,
        method=payment.method,
        receipt=payment.receipt,
        captured_at=payment.captured_at,
        created_at=payment.created_at,
        refunds=[RefundRead.model_validate(r) for r in refunds],
    )


async def list_my_payments(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[MePaymentHistoryItem]:
    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_user_payments(
        db,
        user_id=user_id,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last_pay = page_rows[-1][0]
        next_cursor = encode_cursor(
            {"created_at": last_pay.created_at.isoformat(), "id": str(last_pay.id)}
        )

    items: list[MePaymentHistoryItem] = []
    for pay, booking, venue, dep in page_rows:
        refunds = await repository.list_refunds_for_payment(db, pay.id)
        items.append(
            MePaymentHistoryItem(
                id=pay.id,
                booking_id=pay.booking_id,
                provider=pay.provider,
                razorpay_order_id=pay.razorpay_order_id,
                razorpay_payment_id=pay.razorpay_payment_id,
                amount_paise=pay.amount_paise,
                currency=pay.currency,
                status=pay.status,
                method=pay.method,
                receipt=pay.receipt,
                captured_at=pay.captured_at,
                created_at=pay.created_at,
                refunds=[RefundRead.model_validate(r) for r in refunds],
                booking_reference=booking.reference,
                venue_name=venue.name,
                booking_status=booking.status,
                deposit_status=dep.status if dep else None,
                deposit_amount_paise=dep.amount_paise if dep else 0,
            )
        )
    return CursorPage[MePaymentHistoryItem](items=items, next_cursor=next_cursor)


async def list_staff_payments(
    db: AsyncSession,
    *,
    payment_status: str | None = None,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    booking_id: uuid.UUID | None = None,
    cursor: str | None = None,
    limit: int = 20,
) -> CursorPage[PaymentRead]:
    cursor_created_at: datetime | None = None
    cursor_id: uuid.UUID | None = None
    decoded = decode_cursor(cursor)
    if decoded:
        cursor_created_at = datetime.fromisoformat(str(decoded["created_at"]))
        cursor_id = uuid.UUID(str(decoded["id"]))

    rows = await repository.list_staff_payments(
        db,
        payment_status=payment_status,
        from_dt=from_dt,
        to_dt=to_dt,
        booking_id=booking_id,
        cursor_created_at=cursor_created_at,
        cursor_id=cursor_id,
        limit=limit,
    )
    has_more = len(rows) > limit
    page_rows = rows[:limit]
    next_cursor: str | None = None
    if has_more and page_rows:
        last = page_rows[-1]
        next_cursor = encode_cursor({"created_at": last.created_at.isoformat(), "id": str(last.id)})

    items: list[PaymentRead] = []
    for pay in page_rows:
        refunds = await repository.list_refunds_for_payment(db, pay.id)
        items.append(
            PaymentRead(
                id=pay.id,
                booking_id=pay.booking_id,
                provider=pay.provider,
                razorpay_order_id=pay.razorpay_order_id,
                razorpay_payment_id=pay.razorpay_payment_id,
                amount_paise=pay.amount_paise,
                currency=pay.currency,
                status=pay.status,
                method=pay.method,
                receipt=pay.receipt,
                captured_at=pay.captured_at,
                created_at=pay.created_at,
                refunds=[RefundRead.model_validate(r) for r in refunds],
            )
        )
    return CursorPage[PaymentRead](items=items, next_cursor=next_cursor)


def _assert_mock_enabled(settings: Settings) -> None:
    if (
        settings.app_env != AppEnv.LOCAL
        or settings.payment_provider != PaymentProviderType.MOCK
    ):
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Mock checkout is only available in local mock payment mode.",
            status_code=status.HTTP_404_NOT_FOUND,
        )


async def render_mock_checkout_html(
    db: AsyncSession,
    settings: Settings,
    *,
    order_id: str,
    complete_url: str,
) -> str:
    _assert_mock_enabled(settings)
    payment = await repository.get_payment_by_order_id(db, order_id)
    if payment is None:
        raise AppError(ErrorCode.NOT_FOUND, "Mock order not found.", status_code=404)
    booking = await repository.get_booking_by_id(db, payment.booking_id)
    venue = await repository.get_venue_by_id(db, booking.venue_id) if booking else None

    env = Environment(
        loader=FileSystemLoader(str(TEMPLATES_DIR)),
        autoescape=select_autoescape(enabled_extensions=("html", "j2"), default=True),
    )
    tpl = env.get_template("payments/mock_checkout.html.j2")
    return tpl.render(
        order_id=order_id,
        booking_reference=booking.reference if booking else (payment.receipt or ""),
        venue_name=venue.name if venue else "Campus Venue",
        amount_formatted=format_inr(payment.amount_paise),
        complete_url=complete_url,
    )


async def complete_mock_checkout(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    order_id: str,
    action: str,
) -> MockCheckoutCompleteResponse:
    """Sign and deliver an authentic webhook event into the real webhook handler."""
    _assert_mock_enabled(settings)
    payment = await repository.get_payment_by_order_id(db, order_id)
    if payment is None:
        raise AppError(ErrorCode.NOT_FOUND, "Mock order not found.", status_code=404)

    mock_provider = (
        adapters.payment
        if isinstance(adapters.payment, MockPaymentProvider)
        else MockPaymentProvider(settings.razorpay_key_secret, settings.razorpay_webhook_secret)
    )
    pay_id = f"pay_mock_{secrets.token_hex(6)}"
    created_ts = int(utc_now().timestamp())

    def _sign_and_build(event_name: str, entity: dict[str, Any], event_suffix: str) -> tuple[bytes, str, str]:
        body_dict = {
            "entity": "event",
            "account_id": "acc_sjbit_local",
            "event": event_name,
            "contains": ["payment"],
            "payload": {"payment": {"entity": entity}},
            "created_at": created_ts,
        }
        raw = json.dumps(body_dict, separators=(",", ":")).encode("utf-8")
        sig = mock_provider.sign_webhook(raw)
        ev_id = f"evt_mock_{secrets.token_hex(6)}_{event_suffix}"
        return raw, sig, ev_id

    if action == "pending_then_success":
        auth_raw, auth_sig, auth_ev_id = _sign_and_build(
            "payment.authorized",
            {
                "id": pay_id,
                "entity": "payment",
                "amount": payment.amount_paise,
                "currency": payment.currency,
                "status": "authorized",
                "order_id": order_id,
                "method": "upi",
            },
            "auth",
        )
        await WebhookService.handle_razorpay_webhook(
            db,
            redis,
            settings,
            adapters,
            raw_body=auth_raw,
            signature=auth_sig,
            event_id_header=auth_ev_id,
        )

    if action == "failure":
        event_name = "payment.failed"
        entity = {
            "id": pay_id,
            "entity": "payment",
            "amount": payment.amount_paise,
            "currency": payment.currency,
            "status": "failed",
            "order_id": order_id,
            "method": "upi",
            "error_code": "BAD_REQUEST_ERROR",
            "error_description": "Simulated payment failure in local mock checkout.",
        }
    else:
        event_name = "payment.captured"
        method = "card" if action == "card_success" else "upi"
        entity = {
            "id": pay_id,
            "entity": "payment",
            "amount": payment.amount_paise,
            "currency": payment.currency,
            "status": "captured",
            "order_id": order_id,
            "method": method,
            "captured": True,
        }

    raw, sig, ev_id = _sign_and_build(event_name, entity, action)
    webhook_res = await WebhookService.handle_razorpay_webhook(
        db,
        redis,
        settings,
        adapters,
        raw_body=raw,
        signature=sig,
        event_id_header=ev_id,
    )

    refreshed_payment = await repository.get_payment_by_order_id(db, order_id)
    refreshed_booking = (
        await repository.get_booking_by_id(db, payment.booking_id)
    )
    return MockCheckoutCompleteResponse(
        order_id=order_id,
        action=action,
        webhook_event=event_name,
        payment_status=str(
            webhook_res.get("payment_status")
            or (refreshed_payment.status if refreshed_payment else payment.status)
        ),
        booking_status=str(
            webhook_res.get("booking_status")
            or (refreshed_booking.status if refreshed_booking else "")
        ),
    )
