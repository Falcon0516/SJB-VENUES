"""Payment provider adapter: Mock (local) vs Razorpay (real)."""

import asyncio
import hashlib
import hmac
import logging
import secrets
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any

from fastapi import status

from app.core.config import Settings, validate_razorpay_config
from app.core.enums import ErrorCode, PaymentProviderType
from app.core.errors import AppError

_logger = logging.getLogger("app.adapters.payment_provider")
_DEFAULT_RAZORPAY_TIMEOUT_SECONDS = 10.0
_MAX_RECEIPT_LEN = 40
_MAX_NOTES_COUNT = 15
_MAX_NOTE_LEN = 256
_PII_NOTE_KEYS = frozenset(
    {"email", "phone", "mobile", "contact", "name", "pan", "gstin", "vpa", "upi", "card"}
)


def _sanitize_receipt(receipt: str) -> str:
    cleaned = receipt.strip()
    if not cleaned:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Payment receipt reference must not be empty.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    return cleaned[:_MAX_RECEIPT_LEN]


def _sanitize_notes(notes: dict[str, str] | None) -> dict[str, str]:
    if not notes:
        return {}
    sanitized: dict[str, str] = {}
    for raw_k, raw_v in notes.items():
        if len(sanitized) >= _MAX_NOTES_COUNT:
            break
        key = str(raw_k).strip()[:_MAX_NOTE_LEN]
        if not key or key.lower() in _PII_NOTE_KEYS:
            continue
        sanitized[key] = str(raw_v).strip()[:_MAX_NOTE_LEN]
    return sanitized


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

    def __init__(
        self,
        key_id: str,
        key_secret: str,
        webhook_secret: str,
        *,
        timeout_seconds: float = _DEFAULT_RAZORPAY_TIMEOUT_SECONDS,
    ) -> None:
        import razorpay

        self.client: Any = razorpay.Client(auth=(key_id, key_secret))
        self.key_secret = key_secret
        self.webhook_secret = webhook_secret
        self.timeout_seconds = timeout_seconds

    async def _call_sdk(self, op_name: str, fn: Any, *args: Any, **kwargs: Any) -> Any:
        try:
            return await asyncio.wait_for(
                asyncio.to_thread(fn, *args, **kwargs),
                timeout=self.timeout_seconds,
            )
        except TimeoutError as exc:
            _logger.warning("Razorpay SDK %s timed out after %.1fs", op_name, self.timeout_seconds)
            raise AppError(
                ErrorCode.SERVICE_UNAVAILABLE,
                "Payment gateway timed out. Please try again.",
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
            ) from exc
        except AppError:
            raise
        except Exception as exc:
            _logger.warning("Razorpay SDK %s failed: %s", op_name, type(exc).__name__)
            raise AppError(
                ErrorCode.PAYMENT_FAILED,
                "Payment gateway request could not be completed. Please try again.",
                status_code=status.HTTP_502_BAD_GATEWAY,
            ) from exc

    async def create_order(
        self,
        *,
        amount_paise: int,
        currency: str = "INR",
        receipt: str,
        notes: dict[str, str] | None = None,
    ) -> PaymentOrderResult:
        if isinstance(amount_paise, bool) or not isinstance(amount_paise, int) or amount_paise < 100:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Payment order amount must be an integer of at least 100 paise.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        normalized_currency = (currency or "INR").strip().upper()
        if normalized_currency != "INR":
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Only INR currency is supported.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        safe_receipt = _sanitize_receipt(receipt)
        safe_notes = _sanitize_notes(notes)
        payload = {
            "amount": amount_paise,
            "currency": normalized_currency,
            "receipt": safe_receipt,
            "payment_capture": 1,
            "notes": safe_notes,
        }
        order = await self._call_sdk("order.create", self.client.order.create, payload)
        if not isinstance(order, dict) or not order.get("id"):
            raise AppError(
                ErrorCode.PAYMENT_FAILED,
                "Payment gateway returned an invalid order response.",
                status_code=status.HTTP_502_BAD_GATEWAY,
            )
        return PaymentOrderResult(
            order_id=str(order["id"]),
            amount_paise=int(order.get("amount", amount_paise)),
            currency=str(order.get("currency", normalized_currency)),
            receipt=str(order.get("receipt", safe_receipt)),
            provider=PaymentProviderType.RAZORPAY.value,
            raw=dict(order),
        )

    def verify_payment_signature(
        self, *, order_id: str, payment_id: str, signature: str
    ) -> bool:
        if (
            not isinstance(order_id, str)
            or not isinstance(payment_id, str)
            or not isinstance(signature, str)
            or not order_id.strip()
            or not payment_id.strip()
            or not signature.strip()
            or not self.key_secret
        ):
            return False
        try:
            msg = f"{order_id}|{payment_id}".encode()
            expected = hmac.new(
                self.key_secret.encode("utf-8"), msg, hashlib.sha256
            ).hexdigest()
            return hmac.compare_digest(expected, signature.strip())
        except Exception:
            return False

    def verify_webhook_signature(self, *, body: bytes, signature: str) -> bool:
        if (
            not isinstance(body, (bytes, bytearray))
            or not isinstance(signature, str)
            or not signature.strip()
            or not self.webhook_secret
        ):
            return False
        try:
            expected = hmac.new(
                self.webhook_secret.encode("utf-8"), bytes(body), hashlib.sha256
            ).hexdigest()
            return hmac.compare_digest(expected, signature.strip())
        except Exception:
            return False

    async def create_refund(
        self,
        *,
        payment_id: str,
        amount_paise: int,
        notes: dict[str, str] | None = None,
    ) -> PaymentRefundResult:
        if isinstance(amount_paise, bool) or not isinstance(amount_paise, int) or amount_paise <= 0:
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Refund amount must be a positive integer in paise.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        if not payment_id or not payment_id.strip():
            raise AppError(
                ErrorCode.VALIDATION_ERROR,
                "Provider payment ID is required for refund.",
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )
        refund = await self._call_sdk(
            "payment.refund",
            self.client.payment.refund,
            payment_id.strip(),
            {"amount": amount_paise, "notes": _sanitize_notes(notes)},
        )
        if not isinstance(refund, dict) or not refund.get("id"):
            raise AppError(
                ErrorCode.PAYMENT_FAILED,
                "Payment gateway returned an invalid refund response.",
                status_code=status.HTTP_502_BAD_GATEWAY,
            )
        raw_status = str(refund.get("status") or "pending").strip().lower()
        mapped_status = raw_status if raw_status in {"pending", "processed", "failed"} else "pending"
        return PaymentRefundResult(
            refund_id=str(refund["id"]),
            payment_id=payment_id.strip(),
            amount_paise=int(refund.get("amount", amount_paise)),
            status=mapped_status,
            raw=dict(refund),
        )

    async def fetch_payment(self, payment_or_order_id: str) -> dict[str, Any]:
        """Fetch latest Razorpay payment entity by payment_id or order_id with timeout."""
        ref = payment_or_order_id.strip()
        if not ref:
            return {}
        if ref.startswith("pay_"):
            fetched = await self._call_sdk("payment.fetch", self.client.payment.fetch, ref)
            return dict(fetched) if isinstance(fetched, dict) else {}
        if ref.startswith("order_"):
            order_payments = await self._call_sdk(
                "order.payments", self.client.order.payments, ref
            )
            items = (
                order_payments.get("items")
                if isinstance(order_payments, dict)
                else None
            )
            if isinstance(items, list) and items:
                captured = [
                    dict(item)
                    for item in items
                    if isinstance(item, dict) and str(item.get("status") or "").lower() == "captured"
                ]
                if captured:
                    return captured[-1]
                first_dict = next((dict(item) for item in items if isinstance(item, dict)), None)
                if first_dict is not None:
                    return first_dict
        return {}


def build_payment_provider(settings: Settings) -> PaymentProviderAdapter:
    validate_razorpay_config(settings)
    if settings.payment_provider == PaymentProviderType.MOCK:
        return MockPaymentProvider(settings.razorpay_key_secret, settings.razorpay_webhook_secret)
    return RazorpayPaymentProvider(
        settings.razorpay_key_id,
        settings.razorpay_key_secret,
        settings.razorpay_webhook_secret,
    )
