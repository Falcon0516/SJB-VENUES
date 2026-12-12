"""Unit tests for hardened RazorpayPaymentProvider adapter behavior."""

import hashlib
import hmac
import os
import time
from typing import Any

import pytest

from app.adapters.payment_provider import RazorpayPaymentProvider
from app.core.enums import ErrorCode
from app.core.errors import AppError


class _FakeOrderResource:
    def __init__(self, *, delay_seconds: float = 0.0) -> None:
        self.delay_seconds = delay_seconds
        self.created_payloads: list[dict[str, Any]] = []
        self.fetched_payments_for_order: list[str] = []

    def create(self, payload: dict[str, Any]) -> dict[str, Any]:
        if self.delay_seconds:
            time.sleep(self.delay_seconds)
        self.created_payloads.append(payload)
        return {
            "id": "order_test_001",
            "amount": payload["amount"],
            "currency": payload["currency"],
            "receipt": payload["receipt"],
        }

    def payments(self, order_id: str) -> dict[str, Any]:
        self.fetched_payments_for_order.append(order_id)
        return {
            "items": [
                {
                    "id": "pay_failed_old",
                    "order_id": order_id,
                    "status": "failed",
                    "amount": 500_000,
                },
                {
                    "id": "pay_captured_latest",
                    "order_id": order_id,
                    "status": "captured",
                    "amount": 500_000,
                    "currency": "INR",
                },
            ]
        }


class _FakePaymentResource:
    def __init__(self, *, refund_status: str = "pending") -> None:
        self.refund_status = refund_status
        self.refund_calls: list[tuple[str, dict[str, Any]]] = []
        self.fetched_ids: list[str] = []

    def refund(self, payment_id: str, payload: dict[str, Any]) -> dict[str, Any]:
        self.refund_calls.append((payment_id, payload))
        return {
            "id": "rfnd_test_001",
            "payment_id": payment_id,
            "amount": payload["amount"],
            "status": self.refund_status,
        }

    def fetch(self, payment_id: str) -> dict[str, Any]:
        self.fetched_ids.append(payment_id)
        return {
            "id": payment_id,
            "order_id": "order_test_001",
            "amount": 500_000,
            "currency": "INR",
            "status": "captured",
            "method": "upi",
        }


class _FakeRazorpayClient:
    def __init__(self, *, delay_seconds: float = 0.0, refund_status: str = "pending") -> None:
        self.order = _FakeOrderResource(delay_seconds=delay_seconds)
        self.payment = _FakePaymentResource(refund_status=refund_status)


def _provider(
    *, delay_seconds: float = 0.0, timeout_seconds: float = 1.0, refund_status: str = "pending"
) -> tuple[RazorpayPaymentProvider, _FakeRazorpayClient]:
    client = _FakeRazorpayClient(delay_seconds=delay_seconds, refund_status=refund_status)
    provider = RazorpayPaymentProvider(
        key_id="rzp_test_demo01",
        key_secret="unit_key_secret_98765",
        webhook_secret="unit_webhook_secret_12345",
        timeout_seconds=timeout_seconds,
    )
    provider.client = client
    return provider, client


async def test_create_order_sanitizes_receipt_notes_and_enforces_auto_capture() -> None:
    provider, client = _provider()
    notes = {
        "booking_id": "bk-1",
        "booking_ref": "SJB-2026-0001",
        "email": "secret@example.com",
        "phone": "+919999999999",
        "long_note": "x" * 400,
        **{f"extra_{i}": f"v{i}" for i in range(20)},
    }
    res = await provider.create_order(
        amount_paise=750_000,
        currency="inr",
        receipt="SJB-VERY-LONG-RECEIPT-IDENTIFIER-OVER-FORTY-CHARS-12345",
        notes=notes,
    )
    assert res.order_id == "order_test_001"
    sent = client.order.created_payloads[0]
    assert sent["amount"] == 750_000
    assert sent["currency"] == "INR"
    assert sent["payment_capture"] == 1
    assert len(sent["receipt"]) <= 40
    assert "email" not in sent["notes"]
    assert "phone" not in sent["notes"]
    assert len(sent["notes"]) <= 15
    assert len(sent["notes"]["long_note"]) <= 256


async def test_create_order_rejects_empty_receipt_and_maps_timeout_safely() -> None:
    provider, _ = _provider()
    with pytest.raises(AppError) as empty_exc:
        await provider.create_order(amount_paise=10_000, receipt="   ")
    assert empty_exc.value.code == ErrorCode.VALIDATION_ERROR

    slow_provider, _ = _provider(delay_seconds=0.25, timeout_seconds=0.05)
    with pytest.raises(AppError) as timeout_exc:
        await slow_provider.create_order(amount_paise=10_000, receipt="SJB-REC-1")
    assert timeout_exc.value.code == ErrorCode.SERVICE_UNAVAILABLE
    assert timeout_exc.value.status_code == 504
    assert "unit_key_secret_98765" not in timeout_exc.value.message


def test_signature_verification_is_constant_time_and_strict() -> None:
    provider, _ = _provider()
    pay_sig = hmac.new(
        b"unit_key_secret_98765", b"order_1|pay_1", hashlib.sha256
    ).hexdigest()
    assert provider.verify_payment_signature(order_id="order_1", payment_id="pay_1", signature=pay_sig)
    assert not provider.verify_payment_signature(order_id="order_1", payment_id="pay_1", signature="tampered")
    assert not provider.verify_payment_signature(order_id="", payment_id="pay_1", signature=pay_sig)

    body = b'{"event":"payment.captured"}'
    wh_sig = hmac.new(b"unit_webhook_secret_12345", body, hashlib.sha256).hexdigest()
    assert provider.verify_webhook_signature(body=body, signature=wh_sig)
    assert not provider.verify_webhook_signature(body=body, signature="bad_sig")
    assert not provider.verify_webhook_signature(body=body, signature="   ")


async def test_create_refund_preserves_pending_status_and_fetch_supports_payment_and_order() -> None:
    provider, client = _provider(refund_status="pending")
    refund = await provider.create_refund(
        payment_id="pay_test_123",
        amount_paise=250_000,
        notes={"reason": "Organiser requested cancellation", "email": "drop@example.com"},
    )
    assert refund.refund_id == "rfnd_test_001"
    assert refund.status == "pending"
    _pid, sent_payload = client.payment.refund_calls[0]
    assert sent_payload["amount"] == 250_000
    assert "email" not in sent_payload["notes"]

    direct = await provider.fetch_payment("pay_direct_1")
    assert direct["id"] == "pay_direct_1"
    assert client.payment.fetched_ids == ["pay_direct_1"]

    by_order = await provider.fetch_payment("order_test_001")
    assert by_order["id"] == "pay_captured_latest"
    assert client.order.fetched_payments_for_order == ["order_test_001"]


@pytest.mark.skipif(
    os.environ.get("RAZORPAY_INTEGRATION_TESTS") != "1",
    reason="Live Razorpay Test Mode contract test requires RAZORPAY_INTEGRATION_TESTS=1.",
)
async def test_live_razorpay_test_mode_order_creation_contract() -> None:
    from app.core.config import get_settings

    settings = get_settings()
    provider = RazorpayPaymentProvider(
        key_id=settings.razorpay_key_id,
        key_secret=settings.razorpay_key_secret,
        webhook_secret=settings.razorpay_webhook_secret,
    )
    order = await provider.create_order(
        amount_paise=10_000,
        currency="INR",
        receipt=f"SJB-CONTRACT-{int(time.time())}",
        notes={"purpose": "contract_smoke"},
    )
    assert order.order_id.startswith("order_")
    assert order.amount_paise == 10_000
