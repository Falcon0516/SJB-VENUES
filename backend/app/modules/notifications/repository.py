"""Database queries for notification templates, delivery logs, and user devices."""

import uuid
from datetime import datetime

from sqlalchemy import and_, func, or_, select, update
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import NotificationChannel, PermissionCode, UserRoleType
from app.core.models.auth import Profile, User
from app.core.models.content import NotificationLog, NotificationTemplate
from app.core.models.rbac import Permission, RolePermission, StaffRole, UserRole
from app.modules.notifications.defaults import DEFAULT_NOTIFICATION_TEMPLATES


async def ensure_default_templates(db: AsyncSession) -> None:
    """Idempotently seed missing default templates without overwriting admin edits."""
    existing_pairs = set(
        (
            await db.execute(
                select(
                    NotificationTemplate.event,
                    NotificationTemplate.channel,
                    NotificationTemplate.locale,
                )
            )
        ).all()
    )
    missing = [
        spec
        for spec in DEFAULT_NOTIFICATION_TEMPLATES
        if (spec.event.value, spec.channel.value, "en") not in existing_pairs
    ]
    if not missing:
        return
    for spec in missing:
        await db.execute(
            pg_insert(NotificationTemplate)
            .values(
                id=None,
                event=spec.event.value,
                channel=spec.channel.value,
                locale="en",
                subject=spec.subject,
                body_template=spec.body_template,
                variables=list(spec.variables),
                dlt_template_id=spec.dlt_template_id,
                is_active=True,
            )
            .on_conflict_do_nothing(
                index_elements=["event", "channel", "locale"]
            )
        )


async def ensure_default_templates_orm(db: AsyncSession) -> None:
    """Idempotently seed missing default templates using ORM (auto-generates UUID v7)."""
    existing_pairs = set(
        (
            await db.execute(
                select(
                    NotificationTemplate.event,
                    NotificationTemplate.channel,
                    NotificationTemplate.locale,
                )
            )
        ).all()
    )
    added = False
    for spec in DEFAULT_NOTIFICATION_TEMPLATES:
        if (spec.event.value, spec.channel.value, "en") not in existing_pairs:
            db.add(
                NotificationTemplate(
                    event=spec.event.value,
                    channel=spec.channel.value,
                    locale="en",
                    subject=spec.subject,
                    body_template=spec.body_template,
                    variables=list(spec.variables),
                    dlt_template_id=spec.dlt_template_id,
                    is_active=True,
                )
            )
            added = True
    if added:
        await db.flush()


async def list_templates(
    db: AsyncSession, *, event: str | None = None, channel: str | None = None
) -> list[NotificationTemplate]:
    stmt = select(NotificationTemplate).order_by(
        NotificationTemplate.event, NotificationTemplate.channel
    )
    if event:
        stmt = stmt.where(NotificationTemplate.event == event)
    if channel:
        stmt = stmt.where(NotificationTemplate.channel == channel)
    return list((await db.execute(stmt)).scalars().all())


async def get_template_by_id(
    db: AsyncSession, template_id: uuid.UUID
) -> NotificationTemplate | None:
    return (
        await db.execute(
            select(NotificationTemplate).where(NotificationTemplate.id == template_id)
        )
    ).scalar_one_or_none()


async def get_template_for_event(
    db: AsyncSession, *, event: str, channel: str, locale: str = "en"
) -> NotificationTemplate | None:
    return (
        await db.execute(
            select(NotificationTemplate).where(
                NotificationTemplate.event == event,
                NotificationTemplate.channel == channel,
                NotificationTemplate.locale == locale,
            )
        )
    ).scalar_one_or_none()


async def get_user_with_profile(
    db: AsyncSession, user_id: uuid.UUID
) -> tuple[User | None, Profile | None]:
    user = (
        await db.execute(
            select(User).where(User.id == user_id, User.archived_at.is_(None))
        )
    ).scalar_one_or_none()
    if user is None:
        return None, None
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == user_id))
    ).scalar_one_or_none()
    return user, profile


async def get_or_create_profile(db: AsyncSession, user_id: uuid.UUID) -> Profile:
    profile = (
        await db.execute(select(Profile).where(Profile.user_id == user_id))
    ).scalar_one_or_none()
    if profile is None:
        profile = Profile(user_id=user_id, extra={})
        db.add(profile)
        await db.flush()
    return profile


async def get_staff_recipients_with_permission(
    db: AsyncSession, permission_code: str = PermissionCode.BOOKINGS_APPROVE.value
) -> list[tuple[User, Profile | None]]:
    stmt = (
        select(User)
        .join(UserRole, UserRole.user_id == User.id)
        .join(StaffRole, StaffRole.id == UserRole.role_id)
        .join(RolePermission, RolePermission.role_id == StaffRole.id)
        .join(Permission, Permission.id == RolePermission.permission_id)
        .where(
            User.role_type == UserRoleType.STAFF.value,
            User.is_blocked.is_(False),
            User.archived_at.is_(None),
            Permission.code == permission_code,
        )
        .distinct()
    )
    users = list((await db.execute(stmt)).scalars().all())
    if not users:
        return []
    user_ids = [u.id for u in users]
    profiles = {
        p.user_id: p
        for p in (
            await db.execute(select(Profile).where(Profile.user_id.in_(user_ids)))
        )
        .scalars()
        .all()
    }
    return [(u, profiles.get(u.id)) for u in users]


async def list_in_app_notifications(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    unread_only: bool = False,
    cursor_created_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[NotificationLog]:
    stmt = select(NotificationLog).where(
        NotificationLog.user_id == user_id,
        NotificationLog.channel == NotificationChannel.IN_APP.value,
    )
    if unread_only:
        stmt = stmt.where(NotificationLog.read_at.is_(None))
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                NotificationLog.created_at < cursor_created_at,
                and_(
                    NotificationLog.created_at == cursor_created_at,
                    NotificationLog.id < cursor_id,
                ),
            )
        )
    stmt = stmt.order_by(NotificationLog.created_at.desc(), NotificationLog.id.desc()).limit(
        limit + 1
    )
    return list((await db.execute(stmt)).scalars().all())


async def count_unread_in_app(db: AsyncSession, *, user_id: uuid.UUID) -> int:
    val = (
        await db.execute(
            select(func.count(NotificationLog.id)).where(
                NotificationLog.user_id == user_id,
                NotificationLog.channel == NotificationChannel.IN_APP.value,
                NotificationLog.read_at.is_(None),
            )
        )
    ).scalar_one()
    return int(val or 0)


async def get_user_notification(
    db: AsyncSession, *, notification_id: uuid.UUID, user_id: uuid.UUID
) -> NotificationLog | None:
    return (
        await db.execute(
            select(NotificationLog).where(
                NotificationLog.id == notification_id,
                NotificationLog.user_id == user_id,
            )
        )
    ).scalar_one_or_none()


async def mark_all_in_app_read(
    db: AsyncSession, *, user_id: uuid.UUID, now: datetime
) -> int:
    res = await db.execute(
        update(NotificationLog)
        .where(
            NotificationLog.user_id == user_id,
            NotificationLog.channel == NotificationChannel.IN_APP.value,
            NotificationLog.read_at.is_(None),
        )
        .values(read_at=now)
    )
    return int(getattr(res, "rowcount", 0) or 0)


async def list_admin_logs(
    db: AsyncSession,
    *,
    event: str | None = None,
    channel: str | None = None,
    delivery_status: str | None = None,
    booking_id: uuid.UUID | None = None,
    cursor_created_at: datetime | None = None,
    cursor_id: uuid.UUID | None = None,
    limit: int = 20,
) -> list[NotificationLog]:
    stmt = select(NotificationLog)
    if event:
        stmt = stmt.where(NotificationLog.event == event)
    if channel:
        stmt = stmt.where(NotificationLog.channel == channel)
    if delivery_status:
        stmt = stmt.where(NotificationLog.status == delivery_status)
    if booking_id:
        stmt = stmt.where(NotificationLog.booking_id == booking_id)
    if cursor_created_at is not None and cursor_id is not None:
        stmt = stmt.where(
            or_(
                NotificationLog.created_at < cursor_created_at,
                and_(
                    NotificationLog.created_at == cursor_created_at,
                    NotificationLog.id < cursor_id,
                ),
            )
        )
    stmt = stmt.order_by(NotificationLog.created_at.desc(), NotificationLog.id.desc()).limit(
        limit + 1
    )
    return list((await db.execute(stmt)).scalars().all())
