"""Mandatory tests for Alembic migration up/down, exclusion constraints, and append-only audit."""

from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import text
from sqlalchemy.dialects.postgresql import Range
from sqlalchemy.exc import DBAPIError, IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BlockReason, BookingStatus
from app.core.models.bookings import Block, Booking
from app.core.models.system import AuditLog
from tests.conftest import run_alembic_cmd


def test_alembic_migration_up_and_down_roundtrip(test_db_url: str) -> None:
    """Verify v1 migration applies cleanly from base, downgrades to base, and upgrades again."""
    run_alembic_cmd("upgrade", "head", db_url=test_db_url)
    run_alembic_cmd("downgrade", "base", db_url=test_db_url)
    run_alembic_cmd("upgrade", "head", db_url=test_db_url)


async def test_booking_exclusion_constraint_rejects_overlapping_buffered_slots(
    db_session: AsyncSession,
    create_user_in_db,
    create_venue_in_db,
) -> None:
    user = await create_user_in_db()
    venue = await create_venue_in_db(buffer_minutes=30)
    other_venue = await create_venue_in_db(buffer_minutes=30)

    t0 = datetime(2027, 1, 15, 4, 30, tzinfo=UTC)
    b1 = Booking(
        user_id=user.id,
        venue_id=venue.id,
        renter_type="external_individual",
        starts_at=t0,
        ends_at=t0 + timedelta(hours=3),  # 04:30 - 07:30, buffered [04:00, 08:00)
        buffer_minutes=30,
        status=BookingStatus.REQUESTED.value,
        price_snapshot={"total_paise": 100_000},
        total_paise=100_000,
    )
    db_session.add(b1)
    await db_session.flush()
    assert b1.reference.startswith("VH-")

    # Overlapping directly inside the 30-min post-event buffer (07:45 - 09:00 buffered [07:15, 09:30))
    b_overlap_buffer = Booking(
        user_id=user.id,
        venue_id=venue.id,
        renter_type="external_individual",
        starts_at=t0 + timedelta(hours=3, minutes=15),
        ends_at=t0 + timedelta(hours=4, minutes=30),
        buffer_minutes=30,
        status=BookingStatus.CONFIRMED.value,
        price_snapshot={"total_paise": 100_000},
        total_paise=100_000,
    )
    with pytest.raises(IntegrityError):
        async with db_session.begin_nested():
            db_session.add(b_overlap_buffer)
            await db_session.flush()

    # Non-blocking status (cancelled) on overlapping slot is permitted
    b_cancelled = Booking(
        user_id=user.id,
        venue_id=venue.id,
        renter_type="external_individual",
        starts_at=t0,
        ends_at=t0 + timedelta(hours=2),
        buffer_minutes=30,
        status=BookingStatus.CANCELLED.value,
        price_snapshot={"total_paise": 100_000},
        total_paise=100_000,
    )
    db_session.add(b_cancelled)
    await db_session.flush()

    # Non-overlapping slot respecting buffer (08:30 with 30-min buffer starts at 08:00 == b1 upper)
    b_adjacent = Booking(
        user_id=user.id,
        venue_id=venue.id,
        renter_type="external_individual",
        starts_at=t0 + timedelta(hours=4),
        ends_at=t0 + timedelta(hours=6),
        buffer_minutes=30,
        status=BookingStatus.PAYMENT_PENDING.value,
        price_snapshot={"total_paise": 100_000},
        total_paise=100_000,
    )
    db_session.add(b_adjacent)
    await db_session.flush()

    # Different venue at identical time is permitted
    b_other_venue = Booking(
        user_id=user.id,
        venue_id=other_venue.id,
        renter_type="external_individual",
        starts_at=t0,
        ends_at=t0 + timedelta(hours=3),
        buffer_minutes=30,
        status=BookingStatus.CONFIRMED.value,
        price_snapshot={"total_paise": 100_000},
        total_paise=100_000,
    )
    db_session.add(b_other_venue)
    await db_session.flush()


async def test_blocks_exclusion_constraint_rejects_overlap(
    db_session: AsyncSession,
    create_user_in_db,
    create_venue_in_db,
) -> None:
    staff = await create_user_in_db(role_type="staff")
    venue = await create_venue_in_db()
    t0 = datetime(2027, 2, 1, 5, 0, tzinfo=UTC)

    blk1 = Block(
        venue_id=venue.id,
        range=Range(t0, t0 + timedelta(hours=4), bounds="[)"),
        reason=BlockReason.MAINTENANCE.value,
        created_by=staff.id,
        is_active=True,
    )
    db_session.add(blk1)
    await db_session.flush()

    blk_overlap = Block(
        venue_id=venue.id,
        range=Range(t0 + timedelta(hours=2), t0 + timedelta(hours=5), bounds="[)"),
        reason=BlockReason.EXAM.value,
        created_by=staff.id,
        is_active=True,
    )
    with pytest.raises(IntegrityError):
        async with db_session.begin_nested():
            db_session.add(blk_overlap)
            await db_session.flush()


async def test_audit_log_is_append_only_at_db_layer(db_session: AsyncSession) -> None:
    entry = AuditLog(
        action="test.created",
        entity="test_entity",
        entity_id="1",
        after={"ok": True},
    )
    db_session.add(entry)
    await db_session.flush()

    with pytest.raises(DBAPIError, match="append-only"):
        async with db_session.begin_nested():
            await db_session.execute(
                text("UPDATE audit_log SET action = 'tampered' WHERE id = :id"),
                {"id": entry.id},
            )

    with pytest.raises(DBAPIError, match="append-only"):
        async with db_session.begin_nested():
            await db_session.execute(
                text("DELETE FROM audit_log WHERE id = :id"),
                {"id": entry.id},
            )
