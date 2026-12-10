"""Database queries for settings and settings_versions."""

import uuid
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.models.system import Setting, SettingVersion
from app.core.time import utc_now


async def get_setting_row(db: AsyncSession, key: str) -> Setting | None:
    res = await db.execute(select(Setting).where(Setting.key == key))
    return res.scalar_one_or_none()


async def list_setting_rows(db: AsyncSession) -> list[Setting]:
    res = await db.execute(select(Setting).order_by(Setting.key.asc()))
    return list(res.scalars().all())


async def upsert_setting(
    db: AsyncSession,
    *,
    key: str,
    value: Any,
    updated_by: uuid.UUID | None,
    change_note: str | None = None,
) -> tuple[Setting, Any | None]:
    existing = await get_setting_row(db, key)
    before_val = existing.value if existing is not None else None
    now = utc_now()
    if existing is None:
        row = Setting(
            key=key,
            value=value,
            version=1,
            updated_by=updated_by,
            updated_at=now,
        )
        db.add(row)
        version_num = 1
    else:
        existing.value = value
        existing.version += 1
        existing.updated_by = updated_by
        existing.updated_at = now
        row = existing
        version_num = existing.version

    db.add(
        SettingVersion(
            key=key,
            version=version_num,
            value=value,
            change_note=change_note,
            updated_by=updated_by,
            created_at=now,
        )
    )
    await db.flush()
    return row, before_val


async def list_setting_versions(db: AsyncSession, key: str) -> list[SettingVersion]:
    stmt = (
        select(SettingVersion)
        .where(SettingVersion.key == key)
        .order_by(SettingVersion.version.desc())
    )
    res = await db.execute(stmt)
    return list(res.scalars().all())


async def get_setting_version(
    db: AsyncSession, key: str, version: int
) -> SettingVersion | None:
    stmt = select(SettingVersion).where(
        SettingVersion.key == key, SettingVersion.version == version
    )
    res = await db.execute(stmt)
    return res.scalar_one_or_none()
