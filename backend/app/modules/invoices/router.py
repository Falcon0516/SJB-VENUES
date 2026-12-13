"""FastAPI routers for invoices, verification, and invoice template designer."""

import uuid
from datetime import datetime
from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, Request, Response
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.models.auth import User
from app.core.pagination import CursorPage, PaginationParams
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.invoices import service
from app.modules.invoices.schemas import (
    BookingInvoiceBundleResponse,
    InvoiceRead,
    InvoiceReissueRequest,
    InvoiceSummaryRead,
    InvoiceTemplatePreviewRequest,
    InvoiceTemplatePreviewResponse,
    InvoiceTemplateRead,
    InvoiceTemplateSaveDraftRequest,
    InvoiceVerifyResponse,
)
from app.modules.rbac.deps import StaffContext, require_permission

booking_router = APIRouter(prefix="/bookings", tags=["Invoices"])
staff_router = APIRouter(prefix="/staff/invoices", tags=["Staff Invoices"])
public_router = APIRouter(prefix="/invoices", tags=["Invoices"])
admin_router = APIRouter(prefix="/admin/invoice-templates", tags=["Invoice Templates"])


@booking_router.get("/{booking_id}/invoice", response_model=BookingInvoiceBundleResponse)
async def get_booking_invoice(
    booking_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> BookingInvoiceBundleResponse:
    """Return signed invoice download URL and credit notes for a renter's booking."""
    return await service.get_booking_invoice_bundle(
        db, settings, adapters, booking_id=booking_id, user=user
    )


@booking_router.get("/{booking_id}/invoice/pdf")
@booking_router.get("/{booking_id}/receipt/pdf")
async def download_booking_invoice_pdf(
    booking_id: uuid.UUID,
    kind: Literal["tax_invoice", "credit_note"] | None = Query(default=None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> Response:
    """Download invoice/receipt PDF bytes for a booking owned by the renter (or staff)."""
    number, pdf_bytes = await service.get_booking_invoice_pdf_bytes(
        db,
        redis,
        settings,
        adapters,
        booking_id=booking_id,
        user=user,
        kind=kind,
    )
    safe_num = service._safe_filename(number)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{safe_num}.pdf"'},
    )


@staff_router.get("", response_model=CursorPage[InvoiceSummaryRead])
async def list_staff_invoices(
    from_dt: datetime | None = Query(default=None, alias="from"),
    to_dt: datetime | None = Query(default=None, alias="to"),
    kind: str | None = Query(default=None),
    booking_id: uuid.UUID | None = Query(default=None),
    pagination: PaginationParams = Depends(),
    _staff: StaffContext = Depends(require_permission(PermissionCode.INVOICES_VIEW)),
    db: AsyncSession = Depends(get_db),
) -> CursorPage[InvoiceSummaryRead]:
    """List issued tax invoices and credit notes."""
    return await service.list_staff_invoices(
        db,
        from_dt=from_dt,
        to_dt=to_dt,
        kind=kind,
        booking_id=booking_id,
        cursor=pagination.cursor,
        limit=pagination.limit,
    )


@staff_router.get("/{invoice_id}", response_model=InvoiceRead)
async def get_staff_invoice(
    invoice_id: uuid.UUID,
    _staff: StaffContext = Depends(require_permission(PermissionCode.INVOICES_VIEW)),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> InvoiceRead:
    return await service.get_staff_invoice_detail(
        db, settings, adapters, invoice_id=invoice_id
    )


@staff_router.get("/{invoice_id}/pdf")
async def download_staff_invoice_pdf(
    invoice_id: uuid.UUID,
    _staff: StaffContext = Depends(require_permission(PermissionCode.INVOICES_VIEW)),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> Response:
    """Download frozen PDF bytes for an issued invoice or credit note."""
    number, pdf_bytes = await service.get_invoice_pdf_bytes(
        db, settings, adapters, invoice_id=invoice_id
    )
    safe_name = number.replace("/", "_")
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="{safe_name}.pdf"'},
    )


@staff_router.post("/{invoice_id}/reissue", response_model=InvoiceRead)
async def reissue_staff_invoice(
    invoice_id: uuid.UUID,
    payload: InvoiceReissueRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.INVOICES_REISSUE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> InvoiceRead:
    """Reissue a corrected invoice referencing the original invoice with an audit reason."""
    return await service.reissue_invoice(
        db,
        redis,
        settings,
        adapters,
        invoice_id=invoice_id,
        actor=staff.user,
        reason=payload.reason,
        bill_to_override=payload.bill_to_override,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@public_router.get("/verify/{token}", response_model=InvoiceVerifyResponse)
async def verify_invoice(
    token: str,
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> InvoiceVerifyResponse:
    """Public QR verification endpoint returning validity, invoice number, and totals only."""
    return await service.verify_invoice_public(db, settings, token=token)


@admin_router.get("", response_model=list[InvoiceTemplateRead])
async def list_invoice_templates(
    key: str | None = Query(default=None),
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
) -> list[InvoiceTemplateRead]:
    return await service.list_templates(db, key=key)


@admin_router.get("/sample-data")
async def get_invoice_sample_data(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
) -> dict[str, Any]:
    """Return realistic worked-example sample data for the Invoice Template Designer."""
    return service.get_sample_data_payload()


@admin_router.post("/preview", response_model=InvoiceTemplatePreviewResponse)
async def preview_invoice_template(
    payload: InvoiceTemplatePreviewRequest,
    format: Literal["json", "pdf", "png"] = Query(default="json"),
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> Response | InvoiceTemplatePreviewResponse:
    """Validate draft definition and render sample PDF + Page 1 PNG preview."""
    sample_data = await service.build_preview_sample_data(
        db, redis, settings, adapters, payload.definition
    )
    if format in ("pdf", "png"):
        data, media_type = service.render_preview_raw(
            payload.definition, output_format=format, sample_data=sample_data
        )
        return Response(content=data, media_type=media_type)
    return service.preview_template(
        payload.definition, include_png=payload.include_png, sample_data=sample_data
    )


@admin_router.post("", response_model=InvoiceTemplateRead)
async def save_invoice_template_draft(
    payload: InvoiceTemplateSaveDraftRequest,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
) -> InvoiceTemplateRead:
    """Validate and save a new draft version of an invoice template."""
    return await service.save_template_draft(
        db,
        actor=staff.user,
        key=payload.key,
        definition=payload.definition,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/{key}/versions/{version}/publish", response_model=InvoiceTemplateRead)
async def publish_invoice_template_version(
    key: str,
    version: int,
    request: Request,
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
) -> InvoiceTemplateRead:
    """Publish a specific draft version, archiving the previous published version."""
    return await service.publish_template_version(
        db,
        actor=staff.user,
        key=key,
        version=version,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )


@admin_router.post("/{key}/restore/{version}", response_model=InvoiceTemplateRead)
async def restore_invoice_template_version(
    key: str,
    version: int,
    request: Request,
    publish: bool = Query(default=True),
    staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_TAX_INVOICE)),
    db: AsyncSession = Depends(get_db),
) -> InvoiceTemplateRead:
    """Restore a historical template version as a new version (published by default)."""
    return await service.restore_template_version(
        db,
        actor=staff.user,
        key=key,
        version=version,
        publish=publish,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
