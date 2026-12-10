"""Database access functions for invoices, templates, and booking invoice context."""

import uuid
from datetime import datetime

from sqlalchemy import and_, func, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import InvoiceKind, VersionedDocStatus
from app.core.models.auth import Profile, User
from app.core.models.bookings import Booking, BookingAddon
from app.core.models.payments import Invoice, InvoiceTemplate
from app.core.models.venues import Venue


async def list_invoice_templates(
    db: AsyncSession, *, key: str | None = None
) -> list[InvoiceTemplate]:
    stmt = select(InvoiceTemplate).order_by(InvoiceTemplate.key, InvoiceTemplate.version.desc())
    if key:
        stmt = stmt.where(InvoiceTemplate.key == key)
    return list((await db.execute(stmt)).scalars().all())


async def get_published_template(
    db: AsyncSession, *, key: str = "default"
) -> InvoiceTemplate | None:
    return (
        await db.execute(
            select(InvoiceTemplate)
            .where(
                InvoiceTemplate.key == key,
                InvoiceTemplate.status == VersionedDocStatus.PUBLISHED.value,
            )
            .order_by(InvoiceTemplate.version.desc())
            .limit(1)
        )
    ).scalar_one_or_none()


async def get_template_version(
    db: AsyncSession, *, key: str, version: int
) -> InvoiceTemplate | None:
    return (
        await db.execute(
            select(InvoiceTemplate).where(
                InvoiceTemplate.key == key,
                InvoiceTemplate.version == version,
            )
        )
    ).scalar_one_or_none()


async def get_max_template_version(db: AsyncSession, *, key: str) -> int:
    val = (
        await db.execute(
            select(func.max(InvoiceTemplate.version)).where(InvoiceTemplate.key == key)
        )
    ).scalar_one()
    return int(val or 0)


async def archive_published_templates(db: AsyncSession, *, key: str) -> None:
    await db.execute(
        update(InvoiceTemplate)
        .where(
            InvoiceTemplate.key == key,
            InvoiceTemplate.status == VersionedDocStatus.PUBLISHED.value,
        )
        .values(status=VersionedDocStatus.ARCHIVED.value)
    )


async def get_invoice_by_id(db: AsyncSession, invoice_id: uuid.UUID) -> Invoice | None:
    return (
        await db.execute(select(Invoice).where(Invoice.id == invoice_id))
    ).scalar_one_or_none()


async def get_tax_invoice_for_payment(
    db: AsyncSession, payment_id: uuid.UUID
) -> Invoice | None:
    return (
        await db.execute(
            select(Invoice)
            .where(
                Invoice.payment_id == payment_id,
                Invoice.kind == InvoiceKind.TAX_INVOICE.value,
            )
            .order_by(Invoice.issued_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()


async def get_latest_tax_invoice_for_booking(
    db: AsyncSession, booking_id: uuid.UUID
) -> Invoice | None:
    return (
        await db.execute(
            select(Invoice)
            .where(
                Invoice.booking_id == booking_id,
                Invoice.kind == InvoiceKind.TAX_INVOICE.value,
            )
            .order_by(Invoice.issued_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()


async def get_credit_note_for_refund(
    db: AsyncSession, refund_id: uuid.UUID
) -> Invoice | None:
    return (
        await db.execute(
            select(Invoice)
            .where(
                Invoice.refund_id == refund_id,
                Invoice.kind == InvoiceKind.CREDIT_NOTE.value,
            )
            .limit(1)
        )
    ).scalar_one_or_none()


async def list_booking_invoices(db: AsyncSession, booking_id: uuid.UUID) -> list[Invoice]:
    return list(
        (
            await db.execute(
                select(Invoice)
                .where(Invoice.booking_id == booking_id)
                .order_by(Invoice.issued_at.desc())
            )
        )
        .scalars()
        .all()
    )


async def list_staff_invoices(
    db: AsyncSession,
    *,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    kind: str | None = None,
    booking_id: uuid.UUID | None = None,
    cursor_issued_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[Invoice]:
    stmt = select(Invoice)
    if from_dt is not None:
        stmt = stmt.where(Invoice.issued_at >= from_dt)
    if to_dt is not None:
        stmt = stmt.where(Invoice.issued_at <= to_dt)
    if kind:
        stmt = stmt.where(Invoice.kind == kind)
    if booking_id:
        stmt = stmt.where(Invoice.booking_id == booking_id)
    if cursor_issued_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                Invoice.issued_at < cursor_issued_at,
                and_(Invoice.issued_at == cursor_issued_at, Invoice.id < cursor_id),
            )
        )
    stmt = stmt.order_by(Invoice.issued_at.desc(), Invoice.id.desc()).limit(limit + 1)
    return list((await db.execute(stmt)).scalars().all())


async def load_booking_invoice_context(
    db: AsyncSession, booking_id: uuid.UUID
) -> tuple[Booking | None, User | None, Profile | None, Venue | None, list[BookingAddon]]:
    booking = (
        await db.execute(select(Booking).where(Booking.id == booking_id))
    ).scalar_one_or_none()
    if booking is None:
        return None, None, None, None, []
    user = (
        await db.execute(select(User).where(User.id == booking.user_id))
    ).scalar_one_or_none()
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == booking.user_id))
    ).scalar_one_or_none()
    venue = (
        await db.execute(select(Venue).where(Venue.id == booking.venue_id))
    ).scalar_one_or_none()
    addons = list(
        (
            await db.execute(
                select(BookingAddon).where(BookingAddon.booking_id == booking.id)
            )
        )
        .scalars()
        .all()
    )
    return booking, user, profile, venue, addons
