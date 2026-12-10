"""Typed settings service with Redis caching, validation, versioning, and audit log."""

import json
from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.core.models.auth import User
from app.modules.audit import service as audit_service
from app.modules.settings import repository
from app.modules.settings.registry import (
    FLAG_KEY_PATTERN,
    SETTINGS_REGISTRY,
    resolve_spec,
    validate_setting_value,
)
from app.modules.settings.schemas import SettingRead, SettingVersionRead

SETTINGS_CACHE_PREFIX = "settings:key:"
SETTINGS_PUBLIC_CACHE_KEY = "settings:public"
SETTINGS_CACHE_TTL = 300


async def invalidate_setting_cache(redis: Redis, key: str) -> None:
    await redis.delete(f"{SETTINGS_CACHE_PREFIX}{key}", SETTINGS_PUBLIC_CACHE_KEY)


async def get_setting_value(db: AsyncSession, redis: Redis, key: str) -> Any:
    spec = resolve_spec(key)
    cache_key = f"{SETTINGS_CACHE_PREFIX}{key}"
    cached = await redis.get(cache_key)
    if cached is not None:
        return json.loads(cached)

    row = await repository.get_setting_row(db, key)
    value = row.value if row is not None else spec.default
    await redis.set(cache_key, json.dumps(value, default=str), ex=SETTINGS_CACHE_TTL)
    return value


async def get_setting_detail(db: AsyncSession, key: str) -> SettingRead:
    spec = resolve_spec(key)
    row = await repository.get_setting_row(db, key)
    return SettingRead(
        key=key,
        value=row.value if row is not None else spec.default,
        version=row.version if row is not None else 0,
        is_public=spec.is_public,
        write_permission=spec.write_permission,
        description=spec.description,
        updated_at=row.updated_at if row is not None else None,
    )


async def list_all_settings(db: AsyncSession) -> list[SettingRead]:
    rows = {r.key: r for r in await repository.list_setting_rows(db)}
    items: list[SettingRead] = []
    seen: set[str] = set()

    for key, spec in SETTINGS_REGISTRY.items():
        seen.add(key)
        row = rows.get(key)
        items.append(
            SettingRead(
                key=key,
                value=row.value if row is not None else spec.default,
                version=row.version if row is not None else 0,
                is_public=spec.is_public,
                write_permission=spec.write_permission,
                description=spec.description,
                updated_at=row.updated_at if row is not None else None,
            )
        )

    for key, row in rows.items():
        if key not in seen and FLAG_KEY_PATTERN.match(key):
            spec = resolve_spec(key)
            items.append(
                SettingRead(
                    key=key,
                    value=row.value,
                    version=row.version,
                    is_public=spec.is_public,
                    write_permission=spec.write_permission,
                    description=spec.description,
                    updated_at=row.updated_at,
                )
            )
    return sorted(items, key=lambda x: x.key)


async def get_public_settings(db: AsyncSession, redis: Redis) -> dict[str, Any]:
    cached = await redis.get(SETTINGS_PUBLIC_CACHE_KEY)
    if cached is not None:
        data = json.loads(cached)
        assert isinstance(data, dict)
        return data

    rows = {r.key: r for r in await repository.list_setting_rows(db)}
    public_payload: dict[str, Any] = {}

    for key, spec in SETTINGS_REGISTRY.items():
        if spec.is_public:
            row = rows.get(key)
            public_payload[key] = row.value if row is not None else spec.default

    for key, row in rows.items():
        if key not in public_payload and FLAG_KEY_PATTERN.match(key):
            public_payload[key] = row.value

    await redis.set(
        SETTINGS_PUBLIC_CACHE_KEY, json.dumps(public_payload, default=str), ex=SETTINGS_CACHE_TTL
    )
    return public_payload


async def update_setting(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: str,
    raw_value: Any,
    change_note: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> SettingRead:
    spec = resolve_spec(key)
    validated_value = validate_setting_value(key, raw_value)
    row, before_val = await repository.upsert_setting(
        db,
        key=key,
        value=validated_value,
        updated_by=actor.id,
        change_note=change_note,
    )
    await audit_service.log(
        db,
        actor,
        "settings.update",
        "setting",
        key,
        before={"value": before_val} if before_val is not None else None,
        after={"value": validated_value, "version": row.version, "change_note": change_note},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_setting_cache(redis, key)

    return SettingRead(
        key=key,
        value=row.value,
        version=row.version,
        is_public=spec.is_public,
        write_permission=spec.write_permission,
        description=spec.description,
        updated_at=row.updated_at,
    )


async def list_versions(db: AsyncSession, key: str) -> list[SettingVersionRead]:
    resolve_spec(key)
    rows = await repository.list_setting_versions(db, key)
    return [SettingVersionRead.model_validate(r) for r in rows]


async def restore_version(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: str,
    version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> SettingRead:
    resolve_spec(key)
    ver_row = await repository.get_setting_version(db, key, version)
    if ver_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Version {version} not found for setting '{key}'.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    return await update_setting(
        db,
        redis,
        actor=actor,
        key=key,
        raw_value=ver_row.value,
        change_note=f"Restored from version {version}",
        ip=ip,
        request_id=request_id,
    )
