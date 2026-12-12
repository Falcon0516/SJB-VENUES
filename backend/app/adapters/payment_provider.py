"""Payment provider adapter: Mock (local) vs Razorpay (real)."""

import asyncio
import hashlib
import hmac
import secrets
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any

from app.core.config import Settings, validate_razorpay_config
from app.core.enums import PaymentProviderType


@dataclass(slots=True)
class PaymentOrderResult:
    order_id: str
    amount_paise: int
    currency: str
    receipt: str
    provider: str
    raw: dict[str, Any] = field(default_factory=dict)


@dataclass(slots=True)
class PaymentRefundResult:
    refund_id: str
    payment_id: str
    amount_paise: int
    status: str
    raw: dict[str, Any] = field(default_factory=dict)


class PaymentProviderAdapter(ABC):
    @abstractmethod
    async def create_order(
        self,
        *,
        amount_paise: int,
        currency: str = "INR",
        receipt: str,
        notes: dict[str, str] | None = None,
    ) -> PaymentOrderResult: ...

    @abstractmethod
    def verify_payment_signature(
        self, *, order_id: str, payment_id: str, signature: str
    ) -> bool: ...

    @abstractmethod
    def verify_webhook_signature(self, *, body: bytes, signature: str) -> bool: ...

    @abstractmethod
    async def create_refund(
        self,
        *,
        payment_id: str,
        amount_paise: int,
        notes: dict[str, str] | None = None,
    ) -> PaymentRefundResult: ...


class MockPaymentProvider(PaymentProviderAdapter):
    """Deterministic local payment adapter mirroring Razorpay HMAC-SHA256 flows."""

    def __init__(self, key_secret: str, webhook_secret: str) -> None:
        self.key_secret = key_secret
        self.webhook_secret = webhook_secret

    async def create_order(
        self,
        *,
        amount_paise: int,
        currency: str = "INR",
        receipt: str,
        notes: dict[str, str] | None = None,
    ) -> PaymentOrderResult:
        order_id = f"order_mock_{secrets.token_hex(8)}"
        raw = {
            "id": order_id,
            "entity": "order",
            "amount": amount_paise,
            "currency": currency,
            "receipt": receipt,
            "status": "created",
            "notes": notes or {},
        }
        return PaymentOrderResult(
            order_id=order_id,
            amount_paise=amount_paise,
            currency=currency,
            receipt=receipt,
            provider=PaymentProviderType.MOCK.value,
            raw=raw,
        )

    def sign_payment(self, order_id: str, payment_id: str) -> str:
        msg = f"{order_id}|{payment_id}".encode()
        return hmac.new(self.key_secret.encode("utf-8"), msg, hashlib.sha256).hexdigest()

    def verify_payment_signature(
        self, *, order_id: str, payment_id: str, signature: str
    ) -> bool:
        expected = self.sign_payment(order_id, payment_id)
        return hmac.compare_digest(expected, signature)

    def sign_webhook(self, body: bytes) -> str:
        return hmac.new(self.webhook_secret.encode("utf-8"), body, hashlib.sha256).hexdigest()

    def verify_webhook_signature(self, *, body: bytes, signature: str) -> bool:
        expected = self.sign_webhook(body)
        return hmac.compare_digest(expected, signature)

    async def create_refund(
        self,
        *,
        payment_id: str,
        amount_paise: int,
        notes: dict[str, str] | None = None,
    ) -> PaymentRefundResult:
        refund_id = f"rfnd_mock_{secrets.token_hex(8)}"
        return PaymentRefundResult(
            refund_id=refund_id,
            payment_id=payment_id,
            amount_paise=amount_paise,
            status="processed",
            raw={
                "id": refund_id,
                "payment_id": payment_id,
                "amount": amount_paise,
                "status": "processed",
                "notes": notes or {},
            },
        )


class RazorpayPaymentProvider(PaymentProviderAdapter):
    """Production Razorpay SDK + HMAC verification adapter."""

    def __init__(self, key_id: str, key_secret: str, webhook_secret: str) -> None:
        import razorpay

        self.client: Any = razorpay.Client(auth=(key_id, key_secret))
        self.key_secret = key_secret
        self.webhook_secret = webhook_secret

    async def create_order(
        self,
        *,
        amount_paise: int,
        currency: str = "INR",
        receipt: str,
        notes: dict[str, str] | None = None,
    ) -> PaymentOrderResult:
        payload = {
            "amount": amount_paise,
            "currency": currency,
            "receipt": receipt,
            "notes": notes or {},
        }
        order = await asyncio.to_thread(self.client.order.create, payload)
        return PaymentOrderResult(
            order_id=str(order["id"]),
            amount_paise=int(order["amount"]),
            currency=str(order["currency"]),
            receipt=str(order.get("receipt", receipt)),
            provider=PaymentProviderType.RAZORPAY.value,
            raw=dict(order),
        )

    def verify_payment_signature(
        self, *, order_id: str, payment_id: str, signature: str
    ) -> bool:
        try:
            self.client.utility.verify_payment_signature(
                {
                    "razorpay_order_id": order_id,
                    "razorpay_payment_id": payment_id,
                    "razorpay_signature": signature,
                }
            )
            return True
        except Exception:
            return False

    def verify_webhook_signature(self, *, body: bytes, signature: str) -> bool:
        expected = hmac.new(
            self.webhook_secret.encode("utf-8"), body, hashlib.sha256
        ).hexdigest()
        return hmac.compare_digest(expected, signature)

    async def create_refund(
        self,
        *,
        payment_id: str,
        amount_paise: int,
        notes: dict[str, str] | None = None,
    ) -> PaymentRefundResult:
        refund = await asyncio.to_thread(
            self.client.payment.refund,
            payment_id,
            {"amount": amount_paise, "notes": notes or {}},
        )
        return PaymentRefundResult(
            refund_id=str(refund["id"]),
            payment_id=payment_id,
            amount_paise=int(refund["amount"]),
            status=str(refund.get("status", "pending")),
            raw=dict(refund),
        )


def build_payment_provider(settings: Settings) -> PaymentProviderAdapter:
    validate_razorpay_config(settings)
    if settings.payment_provider == PaymentProviderType.MOCK:
        return MockPaymentProvider(settings.razorpay_key_secret, settings.razorpay_webhook_secret)
    return RazorpayPaymentProvider(
        settings.razorpay_key_id,
        settings.razorpay_key_secret,
        settings.razorpay_webhook_secret,
    )
