"""Database queries for users, profiles, refresh tokens, and staff TOTP."""

import uuid
from datetime import datetime
from typing import Any, cast

from sqlalchemy import CursorResult, or_, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.models.auth import Profile, RefreshToken, StaffTotp, User
from app.core.time import utc_now


async def get_user_by_id(db: AsyncSession, user_id: uuid.UUID) -> User | None:
    stmt = select(User).where(User.id == user_id, User.archived_at.is_(None))
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def get_user_by_email(db: AsyncSession, email: str) -> User | None:
    stmt = select(User).where(
        User.email == email.lower().strip(), User.archived_at.is_(None)
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def get_user_by_phone(db: AsyncSession, phone: str) -> User | None:
    stmt = select(User).where(User.phone == phone.strip(), User.archived_at.is_(None))
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def get_user_by_identifier(db: AsyncSession, identifier: str) -> User | None:
    from app.modules.notifications.hod_resolver import normalize_e164_phone

    clean = identifier.strip()
    phone_candidates = {clean}
    norm = normalize_e164_phone(clean)
    if norm:
        phone_candidates.add(norm)
    stmt = select(User).where(
        or_(User.email == clean.lower(), User.phone.in_(phone_candidates)),
        User.archived_at.is_(None),
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def get_user_by_firebase_uid(db: AsyncSession, firebase_uid: str) -> User | None:
    stmt = select(User).where(User.firebase_uid == firebase_uid, User.archived_at.is_(None))
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def create_user_with_profile(
    db: AsyncSession,
    *,
    name: str,
    email: str | None = None,
    phone: str | None = None,
    role_type: str = "renter",
    renter_type: str | None = None,
    auth_providers: list[str] | None = None,
    password_hash: str | None = None,
    is_verified: bool = False,
    firebase_uid: str | None = None,
) -> User:
    user = User(
        name=name,
        email=email.lower().strip() if email else None,
        phone=phone.strip() if phone else None,
        role_type=role_type,
        renter_type=renter_type,
        auth_providers=auth_providers or [],
        password_hash=password_hash,
        is_verified=is_verified,
        firebase_uid=firebase_uid,
    )
    db.add(user)
    await db.flush()
    profile = Profile(user_id=user.id)
    db.add(profile)
    await db.flush()
    return user


async def create_refresh_token_row(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    family_id: uuid.UUID,
    token_hash: str,
    expires_at: datetime,
    user_agent: str | None = None,
    ip_address: str | None = None,
) -> RefreshToken:
    row = RefreshToken(
        user_id=user_id,
        family_id=family_id,
        token_hash=token_hash,
        expires_at=expires_at,
        user_agent=user_agent,
        ip_address=ip_address,
    )
    db.add(row)
    await db.flush()
    return row


async def get_refresh_token_by_hash(
    db: AsyncSession, token_hash: str, *, for_update: bool = False
) -> RefreshToken | None:
    stmt = select(RefreshToken).where(RefreshToken.token_hash == token_hash)
    if for_update:
        stmt = stmt.with_for_update()
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def revoke_token_family(db: AsyncSession, family_id: uuid.UUID) -> int:
    now = utc_now()
    stmt = (
        update(RefreshToken)
        .where(RefreshToken.family_id == family_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=now)
    )
    res = cast(CursorResult[Any], await db.execute(stmt))
    return int(res.rowcount or 0)


async def revoke_all_user_refresh_tokens(db: AsyncSession, user_id: uuid.UUID) -> int:
    now = utc_now()
    stmt = (
        update(RefreshToken)
        .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=now)
    )
    res = cast(CursorResult[Any], await db.execute(stmt))
    return int(res.rowcount or 0)


async def get_staff_totp(db: AsyncSession, user_id: uuid.UUID) -> StaffTotp | None:
    res = await db.execute(select(StaffTotp).where(StaffTotp.user_id == user_id))
    return res.scalar_one_or_none()


async def get_profile_by_user_id(db: AsyncSession, user_id: uuid.UUID) -> Profile | None:
    res = await db.execute(select(Profile).where(Profile.user_id == user_id))
    return res.scalar_one_or_none()


async def get_or_create_profile(db: AsyncSession, user_id: uuid.UUID) -> Profile:
    profile = await get_profile_by_user_id(db, user_id)
    if profile is None:
        profile = Profile(user_id=user_id, extra={})
        db.add(profile)
        await db.flush()
    return profile


async def get_user_by_phone_excluding(
    db: AsyncSession, phone: str, *, exclude_user_id: uuid.UUID
) -> User | None:
    stmt = select(User).where(
        User.phone == phone.strip(),
        User.id != exclude_user_id,
        User.archived_at.is_(None),
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def get_user_by_email_excluding(
    db: AsyncSession, email: str, *, exclude_user_id: uuid.UUID
) -> User | None:
    stmt = select(User).where(
        User.email == email.lower().strip(),
        User.id != exclude_user_id,
        User.archived_at.is_(None),
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()


async def list_users_for_admin(
    db: AsyncSession, *, role_type: str | None = None
) -> list[User]:
    stmt = select(User).where(User.archived_at.is_(None))
    if role_type:
        stmt = stmt.where(User.role_type == role_type)
    stmt = stmt.order_by(User.role_type.asc(), User.name.asc(), User.created_at.asc())
    return list((await db.execute(stmt)).scalars().all())


async def replace_user_primary_role(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    role_id: uuid.UUID,
    assigned_by: uuid.UUID | None = None,
) -> None:
    from sqlalchemy import delete

    from app.core.models.rbac import UserRole

    await db.execute(delete(UserRole).where(UserRole.user_id == user_id))
    db.add(UserRole(user_id=user_id, role_id=role_id, assigned_by=assigned_by))
    await db.flush()


async def replace_user_venue_assignments(
    db: AsyncSession,
    *,
    user_id: uuid.UUID,
    venue_ids: list[uuid.UUID],
) -> None:
    from sqlalchemy import delete

    from app.core.models.rbac import UserVenueAssignment

    await db.execute(
        delete(UserVenueAssignment).where(UserVenueAssignment.user_id == user_id)
    )
    for vid in dict.fromkeys(venue_ids):
        db.add(UserVenueAssignment(user_id=user_id, venue_id=vid))
    await db.flush()

