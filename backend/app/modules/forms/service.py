"""Forms storage & versioning service for customiser and profile form schemas."""

from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, FormKey, VersionedDocStatus
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.content import FormDefinition, FormVersion
from app.core.publishing import (
    PublishReceipt,
    compute_diff,
    emit_published_event,
    generate_confirmation_token,
    invalidate_caches,
    verify_confirmation_token,
)
from app.core.time import utc_now
from app.modules.audit import service as audit_service
from app.modules.forms.schemas import (
    FormDefinitionRead,
    FormPreviewResponse,
    FormSchemaDocument,
    FormVersionItem,
)

FORMS_CACHE_PREFIX = "forms:"
FORMS_CACHE_TTL = 300


async def _get_draft_row(db: AsyncSession, key: FormKey) -> FormDefinition | None:
    stmt = select(FormDefinition).where(
        FormDefinition.key == key.value, FormDefinition.version == 0
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def _get_published_row(db: AsyncSession, key: FormKey) -> FormDefinition | None:
    stmt = (
        select(FormDefinition)
        .where(
            FormDefinition.key == key.value,
            FormDefinition.status == VersionedDocStatus.PUBLISHED.value,
            FormDefinition.version > 0,
        )
        .order_by(FormDefinition.version.desc())
    )
    return (await db.execute(stmt)).scalars().first()


async def _get_max_version(db: AsyncSession, key: FormKey) -> int:
    max_d = int(
        (
            await db.execute(
                select(func.coalesce(func.max(FormDefinition.version), 0)).where(
                    FormDefinition.key == key.value
                )
            )
        ).scalar_one()
        or 0
    )
    max_v = int(
        (
            await db.execute(
                select(func.coalesce(func.max(FormVersion.version), 0)).where(
                    FormVersion.form_key == key.value
                )
            )
        ).scalar_one()
        or 0
    )
    return max(max_d, max_v)


async def get_public_form(
    db: AsyncSession, redis: Redis, key: FormKey
) -> FormDefinitionRead:
    cache_key = f"{FORMS_CACHE_PREFIX}{key.value}"
    cached = await redis.get(cache_key)
    if cached is not None:
        return FormDefinitionRead.model_validate_json(cached)

    row = await _get_published_row(db, key)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Published form '{key.value}' not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    out = FormDefinitionRead(
        key=key,
        version=row.version,
        status=row.status,
        form_schema=dict(row.schema),
        published_at=row.published_at,
    )
    await redis.set(cache_key, out.model_dump_json(by_alias=True), ex=FORMS_CACHE_TTL)
    return out


async def get_admin_form_preview(db: AsyncSession, key: FormKey) -> FormPreviewResponse:
    draft_row = await _get_draft_row(db, key)
    pub_row = await _get_published_row(db, key)
    if draft_row is None and pub_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Form '{key.value}' not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    pub_schema = dict(pub_row.schema) if pub_row else {}
    target_schema = dict(draft_row.schema) if draft_row else pub_schema
    diff = compute_diff(pub_schema if pub_row else None, target_schema)
    token = generate_confirmation_token("form", key.value, target_schema)
    preview = FormDefinitionRead(
        key=key,
        version=(pub_row.version + 1) if (draft_row and pub_row) else (pub_row.version if pub_row else 1),
        status=VersionedDocStatus.DRAFT.value if draft_row else VersionedDocStatus.PUBLISHED.value,
        form_schema=target_schema,
        published_at=pub_row.published_at if pub_row else None,
    )
    return FormPreviewResponse(
        key=key,
        published_version=pub_row.version if pub_row else 0,
        has_pending_draft=draft_row is not None,
        preview=preview,
        diff_summary=diff,
        confirmation_token=token,
    )


async def save_form_draft(
    db: AsyncSession,
    *,
    actor: User,
    key: FormKey,
    schema_doc: FormSchemaDocument,
    ip: str | None = None,
    request_id: str | None = None,
) -> FormPreviewResponse:
    schema_dict: dict[str, Any] = schema_doc.model_dump(mode="json")
    draft_row = await _get_draft_row(db, key)
    pub_row = await _get_published_row(db, key)
    before = dict(draft_row.schema) if draft_row else (dict(pub_row.schema) if pub_row else None)
    now = utc_now()
    if draft_row is None:
        draft_row = FormDefinition(
            key=key.value,
            version=0,
            schema=schema_dict,
            status=VersionedDocStatus.DRAFT.value,
            created_by=actor.id,
            updated_at=now,
        )
        db.add(draft_row)
    else:
        draft_row.schema = schema_dict
        draft_row.created_by = actor.id
        draft_row.updated_at = now
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "form.draft_save",
        "form_definition",
        key.value,
        before=before,
        after=schema_dict,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return await get_admin_form_preview(db, key)


async def publish_form(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: FormKey,
    confirmation_token: str | None,
    change_note: str | None = None,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    draft_row = await _get_draft_row(db, key)
    pub_row = await _get_published_row(db, key)
    if draft_row is None and pub_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Form '{key.value}' has no draft or published version.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    target_schema = dict(draft_row.schema) if draft_row else dict(pub_row.schema)  # type: ignore[union-attr]
    # Re-validate discriminated union schema before publishing
    FormSchemaDocument.model_validate(target_schema)
    verify_confirmation_token(confirmation_token, "form", key.value, target_schema)

    prev_schema = dict(pub_row.schema) if pub_row else None
    diff = compute_diff(prev_schema, target_schema)
    next_version = await _get_max_version(db, key) + 1
    now = utc_now()

    if pub_row is not None:
        pub_row.status = VersionedDocStatus.ARCHIVED.value

    db.add(
        FormDefinition(
            key=key.value,
            version=next_version,
            schema=target_schema,
            status=VersionedDocStatus.PUBLISHED.value,
            created_by=actor.id,
            published_at=now,
        )
    )
    db.add(
        FormVersion(
            form_key=key.value,
            version=next_version,
            schema=target_schema,
            status=VersionedDocStatus.PUBLISHED.value,
            change_note=change_note,
            created_by=actor.id,
            created_at=now,
        )
    )
    if draft_row is not None:
        await db.execute(
            delete(FormDefinition).where(
                FormDefinition.key == key.value, FormDefinition.version == 0
            )
        )
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "form.publish",
        "form_definition",
        key.value,
        before=prev_schema,
        after={"version": next_version, "schema": target_schema},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=[f"{FORMS_CACHE_PREFIX}{key.value}"])
    await emit_published_event(
        entity_type="form",
        entity_id=key.value,
        version=next_version,
        actor_id=actor.id,
    )
    return PublishReceipt(
        entity="form_definition",
        entity_id=key.value,
        version=next_version,
        status=VersionedDocStatus.PUBLISHED.value,
        published_at=now,
        diff_summary=diff,
    )


async def list_form_versions(db: AsyncSession, key: FormKey) -> list[FormVersionItem]:
    stmt = (
        select(FormVersion)
        .where(FormVersion.form_key == key.value)
        .order_by(FormVersion.version.desc())
    )
    rows = list((await db.execute(stmt)).scalars().all())
    return [
        FormVersionItem(
            version=r.version,
            status=r.status,
            change_note=r.change_note,
            created_by=r.created_by,
            created_at=r.created_at,
            form_schema=dict(r.schema),
        )
        for r in rows
    ]


async def restore_form_version(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: FormKey,
    version: int,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    ver_row = (
        await db.execute(
            select(FormVersion).where(
                FormVersion.form_key == key.value, FormVersion.version == version
            )
        )
    ).scalar_one_or_none()
    if ver_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Version {version} not found for form '{key.value}'.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    pub_row = await _get_published_row(db, key)
    prev_schema = dict(pub_row.schema) if pub_row else None
    restored_schema = dict(ver_row.schema)
    diff = compute_diff(prev_schema, restored_schema)
    next_version = await _get_max_version(db, key) + 1
    now = utc_now()

    if pub_row is not None:
        pub_row.status = VersionedDocStatus.ARCHIVED.value
    db.add(
        FormDefinition(
            key=key.value,
            version=next_version,
            schema=restored_schema,
            status=VersionedDocStatus.PUBLISHED.value,
            created_by=actor.id,
            published_at=now,
        )
    )
    db.add(
        FormVersion(
            form_key=key.value,
            version=next_version,
            schema=restored_schema,
            status=VersionedDocStatus.PUBLISHED.value,
            change_note=f"Restored from version {version}",
            created_by=actor.id,
            created_at=now,
        )
    )
    await db.execute(
        delete(FormDefinition).where(FormDefinition.key == key.value, FormDefinition.version == 0)
    )
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "form.restore",
        "form_definition",
        key.value,
        before=prev_schema,
        after={"restored_from": version, "version": next_version, "schema": restored_schema},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(redis, exact_keys=[f"{FORMS_CACHE_PREFIX}{key.value}"])
    await emit_published_event(
        entity_type="form",
        entity_id=key.value,
        version=next_version,
        actor_id=actor.id,
        extra={"restored_from": version},
    )
    return PublishReceipt(
        entity="form_definition",
        entity_id=key.value,
        version=next_version,
        status=VersionedDocStatus.PUBLISHED.value,
        published_at=now,
        diff_summary=diff,
    )
