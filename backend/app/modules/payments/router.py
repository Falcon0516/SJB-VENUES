"""FastAPI routers for payments, Razorpay webhooks, mock checkout, refunds, and deposits."""

import uuid
from datetime import date, datetime
from typing import Any

from fastapi import APIRouter, Depends, Header, Query, Request, status
from fastapi.responses import HTMLResponse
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
from app.modules.payments import reconcile, repository, service
from app.modules.payments.deposits import DepositService
from app.modules.payments.refunds import RefundService
from app.modules.payments.schemas import (
    CreateOrderRequest,
    CreateOrderResponse,
    DepositForfeitRequest,
    DepositRead,
    DepositReleaseRequest,
    MePaymentHistoryItem,
    MockCheckoutCompleteRequest,
    MockCheckoutCompleteResponse,
    PaymentRead,
    ReconciliationReportResponse,
    RefundCreateRequest,
    RefundRead,
    VerifyPaymentRequest,
    VerifyPaymentResponse,
)
from app.modules.payments.webhooks import WebhookService
from app.modules.rbac.deps import StaffContext, require_permission

router = APIRouter(prefix="/payments", tags=["Payments"])
me_router = APIRouter(prefix="/me/payments", tags=["Payments"])
staff_payments_router = APIRouter(prefix="/staff/payments", tags=["Staff Payments"])
staff_deposits_router = APIRouter(prefix="/staff/deposits", tags=["Staff Deposits"])
webhooks_router = APIRouter(prefix="/webhooks", tags=["Webhooks"])
dev_router = APIRouter(prefix="/dev/mock-checkout", tags=["Dev Mock Checkout"])


@router.post("/orders", response_model=CreateOrderResponse)
async def create_payment_order(
    payload: CreateOrderRequest,
    request: Request,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> CreateOrderResponse:
    """Create a payment order from the booking's authoritative server price snapshot."""
    return await service.create_payment_order(
        db,
        redis,
        settings,
        adapters,
        user=user,
        booking_id=payload.booking_id,
        idempotency_key=idempotency_key,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@router.post("/verify", response_model=VerifyPaymentResponse)
async def verify_client_payment(
    payload: VerifyPaymentRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> VerifyPaymentResponse:
    """Verify checkout callback HMAC signature (or pull-verify when demo fallback is enabled)."""
    return await service.verify_client_callback(
        db,
        adapters,
        settings=settings,
        redis=redis,
        user=user,
        order_id=payload.razorpay_order_id,
        payment_id=payload.razorpay_payment_id,
        signature=payload.razorpay_signature,
    )


@router.get("/{payment_id}", response_model=PaymentRead)
async def get_payment(
    payment_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> PaymentRead:
    return await service.get_payment_detail(
        db, payment_id=payment_id, user=user, allow_any=False
    )


@me_router.get("", response_model=CursorPage[MePaymentHistoryItem])
async def list_my_payments(
    pagination: PaginationParams = Depends(),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[MePaymentHistoryItem]:
    """List authenticated renter's payments, refunds, and deposit status."""
    return await service.list_my_payments(
        db, user_id=user.id, cursor=pagination.cursor, limit=pagination.limit
    )


@staff_payments_router.get("", response_model=CursorPage[PaymentRead])
async def list_staff_payments(
    payment_status: str | None = Query(default=None, alias="status"),
    from_dt: datetime | None = Query(default=None, alias="from"),
    to_dt: datetime | None = Query(default=None, alias="to"),
    booking_id: uuid.UUID | None = Query(default=None),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.PAYMENTS_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[PaymentRead]:
    return await service.list_staff_payments(
        db,
        payment_status=payment_status,
        from_dt=from_dt,
        to_dt=to_dt,
        booking_id=booking_id,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@staff_payments_router.get("/reconciliation", response_model=ReconciliationReportResponse)
async def reconcile_payments_for_date(
    target_date: date = Query(..., alias="date"),
    _staff: StaffContext = Depends(require_permission(PermissionCode.PAYMENTS_VIEW)),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> ReconciliationReportResponse:
    """Compare local payment records for an IST date against payment provider fetch."""
    return await reconcile.reconcile_date(db, adapters, target_date=target_date)


@staff_payments_router.post("/{payment_id}/refund", response_model=RefundRead)
async def issue_manual_refund(
    payment_id: uuid.UUID,
    payload: RefundCreateRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.PAYMENTS_REFUND)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> RefundRead:
    """Issue a manual full or partial refund with credit note generation."""
    payment = await repository.get_payment_by_id(db, payment_id)
    if payment is None:
        raise AppError(ErrorCode.NOT_FOUND, "Payment not found.", status_code=404)
    booking = await repository.get_booking_by_id(db, payment.booking_id)
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=404)

    refund = await RefundService.issue(
        db,
        redis,
        settings,
        adapters,
        booking=booking,
        amount_paise=payload.amount_paise,
        reason=payload.reason,
        actor=staff.user,
        payment=payment,
        generate_credit_note=True,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
    await db.commit()
    await db.refresh(refund)
    return RefundRead.model_validate(refund)


@staff_deposits_router.get("/due", response_model=CursorPage[DepositRead])
async def list_due_deposits(
    include_all_held: bool = Query(default=False),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.DEPOSITS_RELEASE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> CursorPage[DepositRead]:
    """List held security deposits eligible for release past configured release_after_hours."""
    return await DepositService.list_due(
        db,
        redis,
        include_all_held=include_all_held,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@staff_deposits_router.post("/{deposit_id}/release", response_model=DepositRead)
async def release_deposit(
    deposit_id: uuid.UUID,
    payload: DepositReleaseRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.DEPOSITS_RELEASE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> DepositRead:
    """Release a held security deposit in full or with itemised deductions."""
    return await DepositService.release(
        db,
        redis,
        settings,
        adapters,
        deposit_id=deposit_id,
        actor=staff.user,
        deductions=payload.deductions,
        notes=payload.notes,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@staff_deposits_router.post("/{deposit_id}/forfeit", response_model=DepositRead)
async def forfeit_deposit(
    deposit_id: uuid.UUID,
    payload: DepositForfeitRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.DEPOSITS_RELEASE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> DepositRead:
    """Forfeit a held security deposit with mandatory reason."""
    return await DepositService.forfeit(
        db,
        redis,
        adapters,
        deposit_id=deposit_id,
        actor=staff.user,
        reason=payload.reason,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@webhooks_router.post("/razorpay")
async def razorpay_webhook(
    request: Request,
    x_razorpay_signature: str | None = Header(default=None, alias="X-Razorpay-Signature"),
    x_razorpay_event_id: str | None = Header(default=None, alias="X-Razorpay-Event-Id"),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> dict[str, Any]:
    """Authoritative Razorpay webhook endpoint verifying HMAC on raw body with DB idempotency."""
    raw_body = await request.body()
    return await WebhookService.handle_razorpay_webhook(
        db,
        redis,
        settings,
        adapters,
        raw_body=raw_body,
        signature=x_razorpay_signature,
        event_id_header=x_razorpay_event_id,
    )


@dev_router.get("/{order_id}", response_class=HTMLResponse)
async def mock_checkout_page(
    order_id: str,
    request: Request,
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> HTMLResponse:
    """Branded local mock checkout page (only active when APP_ENV=local & PAYMENT_PROVIDER=mock)."""
    complete_url = request.url_for("mock_checkout_complete", order_id=order_id).path
    html = await service.render_mock_checkout_html(
        db, settings, order_id=order_id, complete_url=complete_url
    )
    return HTMLResponse(content=html, status_code=status.HTTP_200_OK)


@dev_router.post("/{order_id}/complete", response_model=MockCheckoutCompleteResponse, name="mock_checkout_complete")
async def mock_checkout_complete(
    order_id: str,
    payload: MockCheckoutCompleteRequest,
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> MockCheckoutCompleteResponse:
    """Sign and deliver a mock Razorpay webhook event into the real webhook handler."""
    return await service.complete_mock_checkout(
        db,
        redis,
        settings,
        adapters,
        order_id=order_id,
        action=payload.action,
    )
