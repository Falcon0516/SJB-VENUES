"""Contact, meeting slot CRUD, callback requests, and holiday blackout management."""

import secrets
import uuid
from datetime import datetime, time, timedelta
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import BlockReason, CallbackStatus, ErrorCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.bookings import Block
from app.core.models.content import CallbackRequest, MeetingSlot
from app.core.models.venues import Venue
from app.core.publishing import invalidate_caches
from app.core.time import IST, build_pg_tstzrange, ensure_utc, utc_now
from app.modules.audit import service as audit_service
from app.modules.contact.schemas import (
    BlackoutCreateRequest,
    BlackoutRead,
    CallbackRequestCreate,
    CallbackRequestRead,
    CallbackRequestUpdate,
    MeetingSlotCreate,
    MeetingSlotRead,
    MeetingSlotUpdate,
    PublicContactResponse,
)
from app.modules.settings import service as settings_service
from app.modules.settings.schemas import ContactAdminConfig


async def get_public_contact(db: AsyncSession, redis: Redis) -> PublicContactResponse:
    raw_cfg = await settings_service.get_setting_value(db, redis, "contact.admin")
    cfg = ContactAdminConfig.model_validate(raw_cfg)
    slots = list(
        (
            await db.execute(
                select(MeetingSlot)
                .where(MeetingSlot.is_active.is_(True))
                .order_by(MeetingSlot.day_of_week.asc(), MeetingSlot.start_time.asc())
            )
        )
        .scalars()
        .all()
    )
    return PublicContactResponse(
        phones=cfg.phones,
        email=cfg.email,
        callback_hours=cfg.callback_hours,
        meeting_slots_labels=cfg.meeting_slots,
        meeting_link_template=cfg.meeting_link_template,
        auto_reply=cfg.auto_reply,
        recurring_meeting_slots=[MeetingSlotRead.model_validate(s) for s in slots],
    )


async def submit_callback_request(
    db: AsyncSession,
    redis: Redis,
    *,
    user: User | None,
    payload: CallbackRequestCreate,
) -> CallbackRequestRead:
    raw_cfg = await settings_service.get_setting_value(db, redis, "contact.admin")
    cfg = ContactAdminConfig.model_validate(raw_cfg)
    meeting_link: str | None = None
    if payload.preferred_slot:
        code = secrets.token_hex(4)
        meeting_link = cfg.meeting_link_template.replace("{code}", code)

    row = CallbackRequest(
        user_id=user.id if user else None,
        booking_id=payload.booking_id,
        name=payload.name,
        phone=payload.phone,
        email=payload.email or (user.email if user else None),
        preferred_slot=payload.preferred_slot,
        notes=payload.notes,
        status=CallbackStatus.PENDING.value,
        meeting_link=meeting_link,
    )
    db.add(row)
    await db.flush()
    await db.commit()
    out = CallbackRequestRead.model_validate(row)
    out.auto_reply = cfg.auto_reply
    return out


async def list_meeting_slots(db: AsyncSession) -> list[MeetingSlotRead]:
    rows = list(
        (
            await db.execute(
                select(MeetingSlot).order_by(
                    MeetingSlot.day_of_week.asc(), MeetingSlot.start_time.asc()
                )
            )
        )
        .scalars()
        .all()
    )
    return [MeetingSlotRead.model_validate(r) for r in rows]


async def create_meeting_slot(
    db: AsyncSession,
    *,
    actor: User,
    payload: MeetingSlotCreate,
    ip: str | None = None,
    request_id: str | None = None,
) -> MeetingSlotRead:
    row = MeetingSlot(**payload.model_dump())
    db.add(row)
    await db.flush()
    out = MeetingSlotRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "meeting_slot.create",
        "meeting_slot",
        row.id,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return out


async def update_meeting_slot(
    db: AsyncSession,
    *,
    actor: User,
    slot_id: uuid.UUID,
    payload: MeetingSlotUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> MeetingSlotRead:
    row = (
        await db.execute(select(MeetingSlot).where(MeetingSlot.id == slot_id))
    ).scalar_one_or_none()
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND, "Meeting slot not found.", status_code=status.HTTP_404_NOT_FOUND
        )
    before = MeetingSlotRead.model_validate(row).model_dump(mode="json")
    for k, v in payload.model_dump(exclude_unset=True).items():
        setattr(row, k, v)
    if row.end_time <= row.start_time:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "end_time must be after start_time.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    await db.flush()
    out = MeetingSlotRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "meeting_slot.update",
        "meeting_slot",
        row.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return out


async def delete_meeting_slot(
    db: AsyncSession,
    *,
    actor: User,
    slot_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    row = (
        await db.execute(select(MeetingSlot).where(MeetingSlot.id == slot_id))
    ).scalar_one_or_none()
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND, "Meeting slot not found.", status_code=status.HTTP_404_NOT_FOUND
        )
    before = MeetingSlotRead.model_validate(row).model_dump(mode="json")
    await db.execute(delete(MeetingSlot).where(MeetingSlot.id == slot_id))
    await audit_service.log(
        db,
        actor,
        "meeting_slot.delete",
        "meeting_slot",
        slot_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return {"status": "DELETED", "id": str(slot_id)}


async def list_callback_requests(db: AsyncSession) -> list[CallbackRequestRead]:
    rows = list(
        (await db.execute(select(CallbackRequest).order_by(CallbackRequest.created_at.desc())))
        .scalars()
        .all()
    )
    return [CallbackRequestRead.model_validate(r) for r in rows]


async def update_callback_request(
    db: AsyncSession,
    *,
    actor: User,
    req_id: uuid.UUID,
    payload: CallbackRequestUpdate,
    ip: str | None = None,
    request_id: str | None = None,
) -> CallbackRequestRead:
    row = (
        await db.execute(select(CallbackRequest).where(CallbackRequest.id == req_id))
    ).scalar_one_or_none()
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND, "Callback request not found.", status_code=status.HTTP_404_NOT_FOUND
        )
    before = CallbackRequestRead.model_validate(row).model_dump(mode="json")
    data = payload.model_dump(exclude_unset=True)
    for k, v in data.items():
        if k == "status" and v is not None:
            row.status = v.value if hasattr(v, "value") else str(v)
            if row.status in {CallbackStatus.COMPLETED.value, CallbackStatus.CANCELLED.value}:
                row.resolved_at = utc_now()
        else:
            setattr(row, k, v)
    await db.flush()
    out = CallbackRequestRead.model_validate(row)
    await audit_service.log(
        db,
        actor,
        "callback_request.update",
        "callback_request",
        row.id,
        before=before,
        after=out.model_dump(mode="json"),
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return out


def _block_to_blackout_read(blk: Block) -> BlackoutRead:
    lower = getattr(blk.range, "lower", None)
    upper = getattr(blk.range, "upper", None)
    return BlackoutRead(
        id=blk.id,
        venue_id=blk.venue_id,
        starts_at=lower if lower is not None else blk.created_at,
        ends_at=upper if upper is not None else blk.created_at,
        reason=blk.reason,
        title=blk.title,
        notes=blk.notes,
        is_active=blk.is_active,
        created_at=blk.created_at,
    )


async def list_blackouts(
    db: AsyncSession, *, venue_id: uuid.UUID | None = None
) -> list[BlackoutRead]:
    stmt = (
        select(Block)
        .where(Block.reason == BlockReason.HOLIDAY.value, Block.is_active.is_(True))
        .order_by(Block.created_at.desc())
    )
    if venue_id is not None:
        stmt = stmt.where(Block.venue_id == venue_id)
    rows = list((await db.execute(stmt)).scalars().all())
    return [_block_to_blackout_read(b) for b in rows]


async def create_blackout(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    payload: BlackoutCreateRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> list[BlackoutRead]:
    if payload.venue_ids:
        target_venues = list(
            (
                await db.execute(
                    select(Venue).where(
                        Venue.id.in_(payload.venue_ids), Venue.archived_at.is_(None)
                    )
                )
            )
            .scalars()
            .all()
        )
        if len(target_venues) != len(set(payload.venue_ids)):
            raise AppError(
                ErrorCode.NOT_FOUND,
                "One or more target venues not found.",
                status_code=status.HTTP_404_NOT_FOUND,
            )
    else:
        target_venues = list(
            (await db.execute(select(Venue).where(Venue.archived_at.is_(None)))).scalars().all()
        )

    start_utc = ensure_utc(datetime.combine(payload.date, time.min, tzinfo=IST))
    end_utc = start_utc + timedelta(days=1)
    rng = build_pg_tstzrange(start_utc, end_utc, buffer_minutes=0)

    created: list[Block] = []
    for venue in target_venues:
        blk = Block(
            venue_id=venue.id,
            range=rng,
            reason=BlockReason.HOLIDAY.value,
            title=payload.title,
            notes=payload.notes,
            created_by=actor.id,
            is_active=True,
        )
        db.add(blk)
        created.append(blk)

    try:
        await db.flush()
    except IntegrityError as exc:
        await db.rollback()
        raise AppError(
            ErrorCode.SLOT_UNAVAILABLE,
            "An active block already overlaps this blackout date.",
            status_code=status.HTTP_409_CONFLICT,
        ) from exc

    await audit_service.log(
        db,
        actor,
        "blackout.create",
        "block",
        payload.date.isoformat(),
        after={
            "date": payload.date.isoformat(),
            "title": payload.title,
            "venue_ids": [str(v.id) for v in target_venues],
        },
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=["venues:list", *[f"venue:{v.slug}" for v in target_venues]],
        prefixes=["venues:list:"],
    )
    return [_block_to_blackout_read(b) for b in created]


async def delete_blackout(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    block_id: uuid.UUID,
    ip: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    blk = (
        await db.execute(
            select(Block).where(Block.id == block_id, Block.reason == BlockReason.HOLIDAY.value)
        )
    ).scalar_one_or_none()
    if blk is None:
        raise AppError(
            ErrorCode.NOT_FOUND, "Blackout entry not found.", status_code=status.HTTP_404_NOT_FOUND
        )
    before = _block_to_blackout_read(blk).model_dump(mode="json")
    await db.execute(delete(Block).where(Block.id == block_id))
    await audit_service.log(
        db,
        actor,
        "blackout.delete",
        "block",
        block_id,
        before=before,
        after=None,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=["venues:list"], prefixes=["venues:list:", "venue:"])
    return {"status": "DELETED", "id": str(block_id)}
