"""Pydantic v2 schemas for payments, mock checkout, refunds, deposits, and reconciliation."""

import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class CreateOrderRequest(BaseModel):
    booking_id: uuid.UUID


class CheckoutPayload(BaseModel):
    provider: str
    order_id: str
    key_id: str
    amount_paise: int
    currency: str
    receipt: str
    checkout_url: str | None = None
    prefill: dict[str, str | None] = Field(default_factory=dict)


class CreateOrderResponse(BaseModel):
    payment_id: uuid.UUID
    booking_id: uuid.UUID
    status: str
    checkout: CheckoutPayload


class VerifyPaymentRequest(BaseModel):
    razorpay_order_id: str = Field(min_length=3, max_length=128)
    razorpay_payment_id: str = Field(min_length=3, max_length=128)
    razorpay_signature: str = Field(min_length=3, max_length=256)


class VerifyPaymentResponse(BaseModel):
    payment_id: uuid.UUID
    booking_id: uuid.UUID
    status: str
    booking_status: str
    signature_verified: bool


class RefundRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    payment_id: uuid.UUID
    booking_id: uuid.UUID
    razorpay_refund_id: str | None
    amount_paise: int
    reason: str
    status: str
    initiated_by: uuid.UUID | None
    processed_at: datetime | None
    created_at: datetime


class PaymentRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    booking_id: uuid.UUID
    provider: str
    razorpay_order_id: str | None
    razorpay_payment_id: str | None
    amount_paise: int
    currency: str
    status: str
    method: str | None
    receipt: str | None
    captured_at: datetime | None
    created_at: datetime
    refunds: list[RefundRead] = Field(default_factory=list)


class MePaymentHistoryItem(PaymentRead):
    booking_reference: str
    venue_name: str
    booking_status: str
    deposit_status: str | None = None
    deposit_amount_paise: int = 0


class RefundCreateRequest(BaseModel):
    amount_paise: int = Field(gt=0)
    reason: str = Field(min_length=3, max_length=500)


class DepositDeductionItem(BaseModel):
    reason: str = Field(min_length=2, max_length=300)
    amount_paise: int = Field(gt=0)


class DepositReleaseRequest(BaseModel):
    deductions: list[DepositDeductionItem] = Field(default_factory=list, max_length=20)
    notes: str | None = Field(default=None, max_length=500)


class DepositForfeitRequest(BaseModel):
    reason: str = Field(min_length=3, max_length=500)


class DepositRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    booking_id: uuid.UUID
    booking_reference: str | None = None
    venue_name: str | None = None
    renter_name: str | None = None
    event_ends_at: datetime | None = None
    eligible_at: datetime | None = None
    is_due: bool = False
    amount_paise: int
    status: str
    released_amount_paise: int
    deductions: list[dict[str, object]]
    released_by: uuid.UUID | None
    released_at: datetime | None
    refund_id: uuid.UUID | None
    created_at: datetime


class MockCheckoutCompleteRequest(BaseModel):
    action: Literal["upi_success", "card_success", "failure", "pending_then_success"]


class MockCheckoutCompleteResponse(BaseModel):
    order_id: str
    action: str
    webhook_event: str
    payment_status: str
    booking_status: str


class ReconciliationRow(BaseModel):
    payment_id: uuid.UUID
    booking_id: uuid.UUID
    booking_reference: str
    provider: str
    order_id: str | None
    provider_payment_id: str | None
    amount_paise: int
    local_status: str
    provider_status: str
    matched: bool
    discrepancy: str | None = None


class ReconciliationReportResponse(BaseModel):
    date: date
    total_records: int
    matched_count: int
    mismatch_count: int
    total_captured_paise: int
    items: list[ReconciliationRow]
