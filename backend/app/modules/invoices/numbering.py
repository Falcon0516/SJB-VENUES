"""Gap-free financial-year invoice & credit-note numbering with PostgreSQL row locks."""

import re
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import InvoiceKind
from app.core.models.payments import InvoiceCounter
from app.core.time import financial_year_label, to_ist, utc_now

_SEQ_RE = re.compile(r"\{SEQ(?::(\d+))?\}")


def format_invoice_number(
    *,
    pattern: str,
    seq: int,
    issued_at: datetime | None = None,
    fy_start_month: int = 4,
) -> str:
    """Format an invoice or credit-note number using {FY}, {YYYY}, {MM}, and {SEQ[:n]}."""
    dt = issued_at or utc_now()
    ist = to_ist(dt)
    fy = financial_year_label(dt, fy_start_month=fy_start_month)

    formatted = (
        pattern.replace("{FY}", fy)
        .replace("{YYYY}", f"{ist.year:04d}")
        .replace("{MM}", f"{ist.month:02d}")
    )

    def _replace_seq(match: re.Match[str]) -> str:
        width_str = match.group(1)
        if width_str:
            width = int(width_str)
            return f"{seq:0{width}d}"
        return str(seq)

    return _SEQ_RE.sub(_replace_seq, formatted)


def counter_key_for_fy(fy: str, kind: InvoiceKind | str) -> str:
    kind_val = str(kind)
    if kind_val == InvoiceKind.CREDIT_NOTE.value:
        return f"CN:{fy}"
    return fy


async def allocate_invoice_number(
    db: AsyncSession,
    *,
    kind: InvoiceKind | str,
    pattern: str,
    fy_start_month: int = 4,
    issued_at: datetime | None = None,
) -> tuple[str, str, int]:
    """Allocate the next gap-free sequential number under a FOR UPDATE row lock."""
    now = issued_at or utc_now()
    fy = financial_year_label(now, fy_start_month=fy_start_month)
    counter_key = counter_key_for_fy(fy, kind)

    await db.execute(
        pg_insert(InvoiceCounter)
        .values(financial_year=counter_key, next_seq=1, updated_at=now)
        .on_conflict_do_nothing(index_elements=[InvoiceCounter.financial_year])
    )
    counter = (
        await db.execute(
            select(InvoiceCounter)
            .where(InvoiceCounter.financial_year == counter_key)
            .with_for_update()
        )
    ).scalar_one()

    seq = int(counter.next_seq)
    counter.next_seq = seq + 1
    counter.updated_at = now
    await db.flush()

    number = format_invoice_number(
        pattern=pattern,
        seq=seq,
        issued_at=now,
        fy_start_month=fy_start_month,
    )
    return number, fy, seq
