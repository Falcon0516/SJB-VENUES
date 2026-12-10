"""Pydantic v2 schemas for tax invoices, credit notes, verification, and template designer."""

import uuid
from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.modules.invoices.tax import validate_gstin


class InvoiceSummaryRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    number: str
    booking_id: uuid.UUID
    payment_id: uuid.UUID | None
    refund_id: uuid.UUID | None
    kind: str
    template_version: int
    totals: dict[str, Any]
    issued_at: datetime


class InvoiceRead(InvoiceSummaryRead):
    pdf_url: str | None = None
    verification_url: str | None = None
    data_snapshot: dict[str, Any]


class BookingInvoiceBundleResponse(BaseModel):
    invoice: InvoiceRead
    credit_notes: list[InvoiceRead] = Field(default_factory=list)


class InvoiceVerifyResponse(BaseModel):
    valid: bool
    number: str
    kind: str
    issued_at: datetime
    institution_name: str
    booking_reference: str
    totals: dict[str, Any]


class BillToOverride(BaseModel):
    name: str | None = Field(default=None, max_length=200)
    organisation: str | None = Field(default=None, max_length=255)
    address: str | None = Field(default=None, max_length=500)
    gstin: str | None = Field(default=None, max_length=15)
    state_code: str | None = Field(default=None, max_length=10)
    state_name: str | None = Field(default=None, max_length=100)

    @field_validator("gstin")
    @classmethod
    def check_gstin(cls, v: str | None) -> str | None:
        return validate_gstin(v)


class InvoiceReissueRequest(BaseModel):
    reason: str = Field(min_length=3, max_length=500)
    bill_to_override: BillToOverride | None = None


class InvoiceTemplateRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    key: str
    version: int
    status: str
    definition: dict[str, Any]
    created_by: uuid.UUID | None
    published_at: datetime | None
    created_at: datetime
    updated_at: datetime


class InvoiceTemplateSaveDraftRequest(BaseModel):
    key: str = Field(default="default", min_length=1, max_length=64, pattern=r"^[a-z0-9_-]+$")
    definition: dict[str, Any]


class InvoiceTemplatePreviewRequest(BaseModel):
    definition: dict[str, Any]
    include_png: bool = True


class InvoiceTemplatePreviewResponse(BaseModel):
    page_count: int
    pdf_base64: str
    png_page1_base64: str | None = None
    mime_pdf: str = "application/pdf"
    mime_png: str = "image/png"
