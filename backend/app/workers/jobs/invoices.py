"""ARQ worker jobs for asynchronous invoice PDF backfill and storage verification."""

import uuid
from typing import Any

from app.adapters.registry import get_adapters
from app.core.config import get_settings
from app.core.database import get_session_factory
from app.core.logging import get_logger
from app.modules.invoices import repository
from app.modules.invoices.renderer import render_invoice_pdf
from app.modules.invoices.template_schema import normalize_template_definition

logger = get_logger("app.workers.jobs.invoices")


async def generate_invoice_pdf_job(ctx: dict[str, Any], invoice_id: str) -> str:
    """Render and store an invoice PDF in private storage if missing."""
    session_factory = ctx.get("session_factory") or get_session_factory()
    settings = ctx.get("settings") or get_settings()
    adapters = ctx.get("adapters") or get_adapters()
    inv_uuid = uuid.UUID(invoice_id)

    async with session_factory() as db:
        inv = await repository.get_invoice_by_id(db, inv_uuid)
        if inv is None:
            return "not_found"

        tpl_def = normalize_template_definition(inv.template_snapshot)
        rendered = render_invoice_pdf(tpl_def, inv.data_snapshot, include_page1_png=False)
        pdf_key = inv.pdf_key or f"invoices/backfill/{inv.id.hex}.pdf"
        await adapters.storage.put_bytes(
            bucket=settings.s3_private_bucket,
            key=pdf_key,
            data=rendered.pdf_bytes,
            content_type="application/pdf",
        )
        if inv.pdf_key != pdf_key:
            inv.pdf_key = pdf_key
            await db.commit()
        logger.info("worker_invoice_pdf_stored", invoice_id=invoice_id, pdf_key=pdf_key)
        return pdf_key
