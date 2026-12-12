"""Tests for gated RAZORPAY_DEMO_VERIFY_FALLBACK server pull-verification behavior."""

import hashlib
import hmac
import json
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.payment_provider import RazorpayPaymentProvider
from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.enums import (
    AppEnv,
    AuthMode,
    BookingStatus,
    EmailProviderType,
    PaymentProviderType,
    PaymentStatus,
    SMSProviderType,
    StorageProviderType,
)
from app.core.models.payments import Payment
from app.modules.payments import service
from app.modules.payments.webhooks import WebhookService
from tests.conftest import BookingFactory, FakeAdapterBundle


class _FakeFetchPaymentResource:
    def __init__(self, remote_entity: dict[str, Any]) -> None:
        self.remote_entity = remote_entity
        self.fetch_calls: list[str] = []

    def fetch(self, payment_id: str) -> dict[str, Any]:
        self.fetch_calls.append(payment_id)
        return dict(self.remote_entity)


class _FakeOrderPlaceholder:
    def payments(self, order_id: str) -> dict[str, Any]:
        _ = order_id
        return {"items": []}


class _FakeRazorpayFetchClient:
    def __init__(self, remote_entity: dict[str, Any]) -> None:
        self.payment = _FakeFetchPaymentResource(remote_entity)
        self.order = _FakeOrderPlaceholder()


def _razorpay_test_settings(*, fallback: bool, app_env: AppEnv = AppEnv.LOCAL) -> Settings:
    return Settings(
        _env_file=None,
        app_env=app_env,
        debug=False,
        secret_key="unit-test-app-secret-key-at-least-32-chars",
        database_url="postgresql+asyncpg://u:p@localhost:5432/sjb",
        redis_url="redis://localhost:6379/0",
        allowed_origins=["http://localhost:3000"],
        auth_mode=AuthMode.FIREBASE,
        sms_provider=SMSProviderType.MSG91,
        email_provider=EmailProviderType.SENDGRID,
        storage_provider=StorageProviderType.S3,
        push_provider="fcm",
        payment_provider=PaymentProviderType.RAZORPAY,
        razorpay_key_id="rzp_test_demo01",
        razorpay_key_secret="unit_key_secret_98765",
        razorpay_webhook_secret="unit_webhook_secret_12345",
        razorpay_demo_verify_fallback=fallback,
    )


async def _seed_pending_payment(
    db: AsyncSession,
    *,
    create_user_in_db: Any,
    create_venue_in_db: Any,
    amount_paise: int = 500_000,
) -> tuple[Any, Any, Payment]:
    user = await create_user_in_db()
    venue = await create_venue_in_db()
    starts = datetime.now(UTC).replace(minute=0, second=0, microsecond=0) + timedelta(days=4)
    booking = BookingFactory.build(
        user_id=user.id,
        venue_id=venue.id,
        reference=f"SJB-FB-{uuid.uuid4().hex[:6].upper()}",
        status=BookingStatus.PAYMENT_PENDING.value,
        starts_at=starts,
        ends_at=starts + timedelta(hours=2),
        total_paise=amount_paise,
        price_snapshot={
            "taxable_subtotal_paise": 400_000,
            "gst_paise": 72_000,
            "deposit_paise": 28_000,
            "total_paise": amount_paise,
        },
    )
    db.add(booking)
    await db.flush()
    payment = Payment(
        booking_id=booking.id,
        provider="razorpay",
        razorpay_order_id=f"order_fb_{uuid.uuid4().hex[:10]}",
        amount_paise=amount_paise,
        currency="INR",
        status=PaymentStatus.CREATED.value,
        receipt=booking.reference,
    )
    db.add(payment)
    await db.commit()
    await db.refresh(booking)
    await db.refresh(payment)
    return user, booking, payment


def _sign_checkout(order_id: str, payment_id: str, secret: str) -> str:
    return hmac.new(
        secret.encode("utf-8"),
        f"{order_id}|{payment_id}".encode(),
        hashlib.sha256,
    ).hexdigest()


def _registry_with_provider(
    fake_adapters: FakeAdapterBundle, provider: RazorpayPaymentProvider
) -> AdapterRegistry:
    return AdapterRegistry(
        auth=fake_adapters.auth,
        payment=provider,
        sms=fake_adapters.sms,
        email=fake_adapters.email,
        storage=fake_adapters.storage,
        push=fake_adapters.push,
        llm=fake_adapters.llm,
    )


async def test_verify_fallback_off_returns_processing_until_webhook_arrives(
    seeded_db: AsyncSession,
    redis_client: Redis,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
) -> None:
    user, booking, payment = await _seed_pending_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
    )
    rzp_pay_id = f"pay_off_{uuid.uuid4().hex[:8]}"
    remote_client = _FakeRazorpayFetchClient(
        {
            "id": rzp_pay_id,
            "order_id": payment.razorpay_order_id,
            "amount": payment.amount_paise,
            "currency": "INR",
            "status": "captured",
            "method": "upi",
        }
    )
    provider = RazorpayPaymentProvider(
        key_id="rzp_test_demo01",
        key_secret="unit_key_secret_98765",
        webhook_secret="unit_webhook_secret_12345",
    )
    provider.client = remote_client
    registry = _registry_with_provider(fake_adapters, provider)
    cfg = _razorpay_test_settings(fallback=False)
    sig = _sign_checkout(payment.razorpay_order_id or "", rzp_pay_id, cfg.razorpay_key_secret)

    resp = await service.verify_client_callback(
        seeded_db,
        registry,
        settings=cfg,
        redis=redis_client,
        user=user,
        order_id=payment.razorpay_order_id or "",
        payment_id=rzp_pay_id,
        signature=sig,
    )
    assert resp.signature_verified is True
    assert resp.status == "processing"
    assert resp.booking_status == BookingStatus.PAYMENT_PENDING.value
    assert remote_client.payment.fetch_calls == []


async def test_verify_fallback_on_pull_verifies_capture_and_real_webhook_is_idempotent(
    seeded_db: AsyncSession,
    redis_client: Redis,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
) -> None:
    user, booking, payment = await _seed_pending_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
    )
    rzp_pay_id = f"pay_on_{uuid.uuid4().hex[:8]}"
    remote_client = _FakeRazorpayFetchClient(
        {
            "id": rzp_pay_id,
            "order_id": payment.razorpay_order_id,
            "amount": payment.amount_paise,
            "currency": "INR",
            "status": "captured",
            "method": "card",
        }
    )
    provider = RazorpayPaymentProvider(
        key_id="rzp_test_demo01",
        key_secret="unit_key_secret_98765",
        webhook_secret="unit_webhook_secret_12345",
    )
    provider.client = remote_client
    registry = _registry_with_provider(fake_adapters, provider)
    cfg = _razorpay_test_settings(fallback=True, app_env=AppEnv.LOCAL)
    sig = _sign_checkout(payment.razorpay_order_id or "", rzp_pay_id, cfg.razorpay_key_secret)

    resp = await service.verify_client_callback(
        seeded_db,
        registry,
        settings=cfg,
        redis=redis_client,
        user=user,
        order_id=payment.razorpay_order_id or "",
        payment_id=rzp_pay_id,
        signature=sig,
    )
    assert resp.signature_verified is True
    assert resp.status == "captured"
    assert resp.booking_status == BookingStatus.CONFIRMED.value
    assert remote_client.payment.fetch_calls == [rzp_pay_id]

    # Real delayed Razorpay webhook arriving afterwards must be cleanly idempotent
    wh_body = json.dumps(
        {
            "event": "payment.captured",
            "payload": {
                "payment": {
                    "entity": {
                        "id": rzp_pay_id,
                        "order_id": payment.razorpay_order_id,
                        "amount": payment.amount_paise,
                        "currency": "INR",
                        "status": "captured",
                        "method": "card",
                    }
                }
            },
        }
    ).encode("utf-8")
    wh_sig = hmac.new(
        cfg.razorpay_webhook_secret.encode("utf-8"), wh_body, hashlib.sha256
    ).hexdigest()
    wh_res = await WebhookService.handle_razorpay_webhook(
        seeded_db,
        redis_client,
        cfg,
        registry,
        raw_body=wh_body,
        signature=wh_sig,
        event_id_header=f"evt_delayed_{uuid.uuid4().hex[:6]}",
    )
    assert wh_res["status"] == "already_captured"
    await seeded_db.refresh(booking)
    assert booking.status == BookingStatus.CONFIRMED.value


async def test_verify_fallback_refuses_mismatched_remote_amount_and_prod_env(
    seeded_db: AsyncSession,
    redis_client: Redis,
    fake_adapters: FakeAdapterBundle,
    create_user_in_db: Any,
    create_venue_in_db: Any,
) -> None:
    user, booking, payment = await _seed_pending_payment(
        seeded_db,
        create_user_in_db=create_user_in_db,
        create_venue_in_db=create_venue_in_db,
        amount_paise=500_000,
    )
    rzp_pay_id = f"pay_mismatch_{uuid.uuid4().hex[:6]}"
    remote_client = _FakeRazorpayFetchClient(
        {
            "id": rzp_pay_id,
            "order_id": payment.razorpay_order_id,
            "amount": 100,
            "currency": "INR",
            "status": "captured",
            "method": "upi",
        }
    )
    provider = RazorpayPaymentProvider(
        key_id="rzp_test_demo01",
        key_secret="unit_key_secret_98765",
        webhook_secret="unit_webhook_secret_12345",
    )
    provider.client = remote_client
    registry = _registry_with_provider(fake_adapters, provider)
    cfg = _razorpay_test_settings(fallback=True, app_env=AppEnv.STAGING)
    sig = _sign_checkout(payment.razorpay_order_id or "", rzp_pay_id, cfg.razorpay_key_secret)

    resp = await service.verify_client_callback(
        seeded_db,
        registry,
        settings=cfg,
        redis=redis_client,
        user=user,
        order_id=payment.razorpay_order_id or "",
        payment_id=rzp_pay_id,
        signature=sig,
    )
    assert resp.status == "processing"
    assert resp.booking_status == BookingStatus.PAYMENT_PENDING.value

    prod_cfg = _razorpay_test_settings(fallback=False, app_env=AppEnv.PRODUCTION).model_copy(
        update={"razorpay_demo_verify_fallback": True}
    )
    assert prod_cfg.effective_demo_verify_fallback is False
