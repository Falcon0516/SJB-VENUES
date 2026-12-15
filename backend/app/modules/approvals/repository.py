"""Database repository for approval policies, escalation rules, approval steps, and staff queue."""

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import ColumnElement, Select, and_, func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BookingEventType, BookingStatus
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Booking, BookingAddon, BookingEvent
from app.core.models.content import Document
from app.core.models.venues import ApprovalPolicy, EscalationRule, Venue


async def list_escalation_rules(
    db: AsyncSession, *, include_inactive: bool = True
) -> list[EscalationRule]:
    stmt = (
        select(EscalationRule)
        .where(EscalationRule.archived_at.is_(None))
        .order_by(EscalationRule.priority.asc(), EscalationRule.created_at.asc())
    )
    if not include_inactive:
        stmt = stmt.where(EscalationRule.is_active.is_(True))
    return list((await db.execute(stmt)).scalars().all())


async def get_escalation_rule(db: AsyncSession, rule_id: uuid.UUID) -> EscalationRule | None:
    stmt = select(EscalationRule).where(
        EscalationRule.id == rule_id, EscalationRule.archived_at.is_(None)
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def list_approval_policies(
    db: AsyncSession, *, include_inactive: bool = True
) -> list[ApprovalPolicy]:
    stmt = (
        select(ApprovalPolicy)
        .where(ApprovalPolicy.archived_at.is_(None))
        .order_by(ApprovalPolicy.is_default.desc(), ApprovalPolicy.name.asc())
    )
    if not include_inactive:
        stmt = stmt.where(ApprovalPolicy.is_active.is_(True))
    return list((await db.execute(stmt)).scalars().all())


async def get_approval_policy(
    db: AsyncSession, policy_id: uuid.UUID
) -> ApprovalPolicy | None:
    stmt = select(ApprovalPolicy).where(
        ApprovalPolicy.id == policy_id, ApprovalPolicy.archived_at.is_(None)
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_default_approval_policy(db: AsyncSession) -> ApprovalPolicy | None:
    stmt = (
        select(ApprovalPolicy)
        .where(
            ApprovalPolicy.archived_at.is_(None),
            ApprovalPolicy.is_active.is_(True),
            ApprovalPolicy.is_default.is_(True),
        )
        .order_by(ApprovalPolicy.created_at.asc())
    )
    policy = (await db.execute(stmt)).scalar_one_or_none()
    if policy is not None:
        return policy
    fallback = (
        select(ApprovalPolicy)
        .where(ApprovalPolicy.archived_at.is_(None), ApprovalPolicy.is_active.is_(True))
        .order_by(ApprovalPolicy.created_at.asc())
    )
    return (await db.execute(fallback)).scalar_one_or_none()


async def get_booking_for_update(db: AsyncSession, booking_id: uuid.UUID) -> Booking | None:
    stmt = select(Booking).where(Booking.id == booking_id).with_for_update()
    return (await db.execute(stmt)).scalar_one_or_none()


async def get_booking_with_relations(
    db: AsyncSession, booking_id: uuid.UUID
) -> tuple[Booking, Venue, User, Profile | None] | None:
    stmt = (
        select(Booking, Venue, User, Profile)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .outerjoin(Profile, Profile.user_id == User.id)
        .where(Booking.id == booking_id)
    )
    row = (await db.execute(stmt)).first()
    if row is None:
        return None
    return row[0], row[1], row[2], row[3]


async def list_current_round_approvals(
    db: AsyncSession, booking_id: uuid.UUID
) -> list[tuple[Approval, str | None]]:
    last_resubmit = (
        await db.execute(
            select(BookingEvent.created_at)
            .where(
                BookingEvent.booking_id == booking_id,
                BookingEvent.type == BookingEventType.RESUBMITTED.value,
            )
            .order_by(BookingEvent.created_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()

    stmt = (
        select(Approval, User.name)
        .outerjoin(User, User.id == Approval.decided_by)
        .where(Approval.booking_id == booking_id)
        .order_by(Approval.step_order.asc(), Approval.created_at.asc())
    )
    if last_resubmit is not None:
        stmt = stmt.where(Approval.created_at >= last_resubmit)
    rows = (await db.execute(stmt)).all()
    return [(row[0], row[1]) for row in rows]


async def list_all_approvals_for_booking(
    db: AsyncSession, booking_id: uuid.UUID
) -> list[tuple[Approval, str | None]]:
    stmt = (
        select(Approval, User.name)
        .outerjoin(User, User.id == Approval.decided_by)
        .where(Approval.booking_id == booking_id)
        .order_by(Approval.created_at.asc(), Approval.step_order.asc())
    )
    rows = (await db.execute(stmt)).all()
    return [(row[0], row[1]) for row in rows]


async def list_booking_events(
    db: AsyncSession, booking_id: uuid.UUID
) -> list[tuple[BookingEvent, str | None]]:
    stmt = (
        select(BookingEvent, User.name)
        .outerjoin(User, User.id == BookingEvent.actor_id)
        .where(BookingEvent.booking_id == booking_id)
        .order_by(BookingEvent.created_at.asc(), BookingEvent.id.asc())
    )
    rows = (await db.execute(stmt)).all()
    return [(row[0], row[1]) for row in rows]


async def list_booking_addons(db: AsyncSession, booking_id: uuid.UUID) -> list[BookingAddon]:
    stmt = select(BookingAddon).where(BookingAddon.booking_id == booking_id)
    return list((await db.execute(stmt)).scalars().all())


async def list_booking_documents(
    db: AsyncSession, booking_id: uuid.UUID, user_id: uuid.UUID
) -> list[Document]:
    stmt = (
        select(Document)
        .where((Document.booking_id == booking_id) | (Document.user_id == user_id))
        .order_by(Document.created_at.desc())
    )
    return list((await db.execute(stmt)).scalars().all())


async def get_renter_history_counts(
    db: AsyncSession, user_id: uuid.UUID, exclude_booking_id: uuid.UUID
) -> tuple[int, int, int, int]:
    rows = list(
        (
            await db.execute(
                select(Booking.status).where(
                    Booking.user_id == user_id,
                    Booking.id != exclude_booking_id,
                )
            )
        )
        .scalars()
        .all()
    )
    total = len(rows)
    completed = sum(1 for st in rows if st == BookingStatus.COMPLETED.value)
    cancelled = sum(1 for st in rows if st == BookingStatus.CANCELLED.value)
    rejected = sum(1 for st in rows if st == BookingStatus.REJECTED.value)
    return total, completed, cancelled, rejected


async def query_staff_bookings(
    db: AsyncSession,
    *,
    allowed_venue_ids: list[uuid.UUID] | None,
    statuses: list[str] | None,
    venue_id: uuid.UUID | None,
    date_from: datetime | None,
    date_to: datetime | None,
    renter_type: str | None,
    needs_principal: bool | None,
    min_amount: int | None,
    q: str | None,
    sort: str,
    offset: int,
    limit: int,
) -> list[tuple[Booking, str, str, str | None]]:
    stmt: Select[tuple[Booking, str, str, str | None]] = (
        select(Booking, Venue.name, User.name, Profile.organisation)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .outerjoin(Profile, Profile.user_id == User.id)
    )

    conditions: list[ColumnElement[bool]] = []
    if allowed_venue_ids is not None:
        conditions.append(Booking.venue_id.in_(allowed_venue_ids))
    if statuses:
        conditions.append(Booking.status.in_(statuses))
    if venue_id is not None:
        conditions.append(Booking.venue_id == venue_id)
    if date_from is not None:
        conditions.append(Booking.ends_at >= date_from)
    if date_to is not None:
        conditions.append(Booking.starts_at <= date_to)
    if renter_type:
        conditions.append(Booking.renter_type == renter_type)
    if needs_principal is not None:
        conditions.append(Booking.needs_principal.is_(needs_principal))
    if min_amount is not None:
        conditions.append(Booking.total_paise >= min_amount)
    if q:
        pattern = f"%{q.strip()}%"
        conditions.append(
            or_(
                Booking.reference.ilike(pattern),
                User.name.ilike(pattern),
                User.email.ilike(pattern),
                Venue.name.ilike(pattern),
                Profile.organisation.ilike(pattern),
                func.coalesce(Booking.event_details["title"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["event_name"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["organisation"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["billing_name"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["ai_keyword"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["ai_summary"].astext, "").ilike(pattern),
                func.coalesce(Booking.event_details["purpose"].astext, "").ilike(pattern),
            )
        )

    if conditions:
        stmt = stmt.where(and_(*conditions))

    sort_map: dict[str, tuple[Any, Any]] = {
        "created_desc": (Booking.created_at.desc(), Booking.id.desc()),
        "created_asc": (Booking.created_at.asc(), Booking.id.asc()),
        "starts_asc": (Booking.starts_at.asc(), Booking.id.asc()),
        "starts_desc": (Booking.starts_at.desc(), Booking.id.desc()),
        "amount_desc": (Booking.total_paise.desc(), Booking.id.desc()),
    }
    order_cols = sort_map.get(sort, sort_map["created_desc"])
    stmt = stmt.order_by(*order_cols).offset(offset).limit(limit + 1)
    rows = (await db.execute(stmt)).all()
    return [(r[0], str(r[1]), str(r[2]), r[3]) for r in rows]
