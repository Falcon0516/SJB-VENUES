"""Payment provider reconciliation service comparing local records with provider fetch."""

import asyncio
from datetime import UTC, date, datetime, time, timedelta
from typing import Any

from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.payment_provider import (
    MockPaymentProvider,
    PaymentProviderAdapter,
    RazorpayPaymentProvider,
)
from app.adapters.registry import AdapterRegistry
from app.core.enums import PaymentStatus
from app.core.models.payments import Payment
from app.core.time import IST
from app.modules.payments import repository
from app.modules.payments.schemas import ReconciliationReportResponse, ReconciliationRow


async def fetch_provider_payment(
    provider_adapter: PaymentProviderAdapter,
    payment: Payment,
) -> dict[str, Any]:
    """Fetch remote payment state from Razorpay SDK or deterministic MockProvider."""
    custom_fetch = getattr(provider_adapter, "fetch_payment", None)
    if callable(custom_fetch):
        res = await custom_fetch(payment.razorpay_payment_id or payment.razorpay_order_id or "")
        return dict(res)

    if isinstance(provider_adapter, RazorpayPaymentProvider) and payment.razorpay_payment_id:
        fetched = await asyncio.wait_for(
            asyncio.to_thread(
                provider_adapter.client.payment.fetch, payment.razorpay_payment_id
            ),
            timeout=provider_adapter.timeout_seconds,
        )
        return dict(fetched)

    if isinstance(provider_adapter, MockPaymentProvider):
        return {
            "id": payment.razorpay_payment_id,
            "order_id": payment.razorpay_order_id,
            "amount": payment.amount_paise,
            "currency": payment.currency,
            "status": payment.status,
            "method": payment.method or "mock",
        }

    return {
        "id": payment.razorpay_payment_id,
        "order_id": payment.razorpay_order_id,
        "amount": payment.amount_paise,
        "status": payment.status,
    }


def _statuses_consistent(local_status: str, provider_status: str) -> bool:
    if local_status == provider_status:
        return True
    return local_status in (
        PaymentStatus.REFUNDED.value,
        PaymentStatus.PARTIALLY_REFUNDED.value,
    ) and provider_status in ("captured", "refunded", "partially_refunded")


async def reconcile_date(
    db: AsyncSession,
    adapters: AdapterRegistry,
    *,
    target_date: date,
) -> ReconciliationReportResponse:
    """Compare all payments on a given IST date against payment provider records."""
    start_ist = datetime.combine(target_date, time.min, tzinfo=IST)
    end_ist = start_ist + timedelta(days=1)
    rows = await repository.list_payments_in_window(
        db,
        start_utc=start_ist.astimezone(UTC),
        end_utc=end_ist.astimezone(UTC),
    )

    report_rows: list[ReconciliationRow] = []
    matched_count = 0
    mismatch_count = 0
    total_captured = 0

    for payment, booking in rows:
        provider_data = await fetch_provider_payment(adapters.payment, payment)
        provider_status = str(provider_data.get("status") or payment.status)
        provider_amount = int(provider_data.get("amount") or payment.amount_paise)

        consistent = (
            _statuses_consistent(payment.status, provider_status)
            and provider_amount == payment.amount_paise
        )
        discrepancy: str | None = None
        if not consistent:
            discrepancy = (
                f"local=({payment.status}, {payment.amount_paise}) vs "
                f"provider=({provider_status}, {provider_amount})"
            )
            mismatch_count += 1
        else:
            matched_count += 1

        if payment.status in (
            PaymentStatus.CAPTURED.value,
            PaymentStatus.PARTIALLY_REFUNDED.value,
            PaymentStatus.REFUNDED.value,
        ):
            total_captured += payment.amount_paise

        report_rows.append(
            ReconciliationRow(
                payment_id=payment.id,
                booking_id=booking.id,
                booking_reference=booking.reference,
                provider=payment.provider,
                order_id=payment.razorpay_order_id,
                provider_payment_id=payment.razorpay_payment_id,
                amount_paise=payment.amount_paise,
                local_status=payment.status,
                provider_status=provider_status,
                matched=consistent,
                discrepancy=discrepancy,
            )
        )

    return ReconciliationReportResponse(
        date=target_date,
        total_records=len(report_rows),
        matched_count=matched_count,
        mismatch_count=mismatch_count,
        total_captured_paise=total_captured,
        items=report_rows,
    )
