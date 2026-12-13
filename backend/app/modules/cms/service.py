"""CMS service: public reads, draft/preview/publish/restore with Redis cache invalidation."""

from typing import Any

from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import ErrorCode, Locale, VersionedDocStatus
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.content import CmsBlock, ContentVersion
from app.core.publishing import (
    PublishReceipt,
    compute_diff,
    emit_published_event,
    generate_confirmation_token,
    invalidate_caches,
    sanitize_html,
    verify_confirmation_token,
)
from app.core.time import utc_now
from app.modules.audit import service as audit_service
from app.modules.cms.schemas import (
    CmsBlockAdminSummary,
    CmsBlockPreviewResponse,
    CmsBlockPublicRead,
    CmsVersionItem,
)
from app.modules.settings import service as settings_service

CMS_CACHE_PREFIX = "cms:"
CMS_CACHE_TTL = 300


def _sanitize_cms_content(raw_content: dict[str, Any]) -> dict[str, Any]:
    cleaned = dict(raw_content)
    if "body_html" in cleaned and cleaned["body_html"] is not None:
        cleaned["body_html"] = sanitize_html(str(cleaned["body_html"]))
    return cleaned


def _validate_public_cms_key(key: str) -> str:
    cleaned = key.strip()
    if not cleaned or cleaned.startswith("_") or len(cleaned) > 100:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Content key '{key}' not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    return cleaned


async def _get_draft_row(db: AsyncSession, key: str, locale: str) -> CmsBlock | None:
    stmt = select(CmsBlock).where(
        CmsBlock.key == key, CmsBlock.locale == locale, CmsBlock.version == 0
    )
    return (await db.execute(stmt)).scalar_one_or_none()


async def _get_published_row(db: AsyncSession, key: str, locale: str) -> CmsBlock | None:
    stmt = (
        select(CmsBlock)
        .where(
            CmsBlock.key == key,
            CmsBlock.locale == locale,
            CmsBlock.status == VersionedDocStatus.PUBLISHED.value,
            CmsBlock.version > 0,
        )
        .order_by(CmsBlock.version.desc())
    )
    return (await db.execute(stmt)).scalars().first()


async def _get_max_version(db: AsyncSession, key: str, locale: str) -> int:
    max_b = int(
        (
            await db.execute(
                select(func.coalesce(func.max(CmsBlock.version), 0)).where(
                    CmsBlock.key == key, CmsBlock.locale == locale
                )
            )
        ).scalar_one()
        or 0
    )
    max_v = int(
        (
            await db.execute(
                select(func.coalesce(func.max(ContentVersion.version), 0)).where(
                    ContentVersion.content_key == key, ContentVersion.locale == locale
                )
            )
        ).scalar_one()
        or 0
    )
    return max(max_b, max_v)


async def _attach_live_cancellation_if_needed(
    db: AsyncSession, redis: Redis, key: str, read: CmsBlockPublicRead
) -> CmsBlockPublicRead:
    if key == "cancellation_policy":
        tiers = await settings_service.get_setting_value(db, redis, "cancellation.tiers")
        read.live_cancellation_policy = dict(tiers) if isinstance(tiers, dict) else None
    return read


async def get_public_content(
    db: AsyncSession, redis: Redis, key: str, locale: str = Locale.EN.value
) -> CmsBlockPublicRead:
    clean_key = _validate_public_cms_key(key)
    cache_key = f"{CMS_CACHE_PREFIX}{clean_key}:{locale}"
    cached = await redis.get(cache_key)
    if cached is not None:
        base = CmsBlockPublicRead.model_validate_json(cached)
        return await _attach_live_cancellation_if_needed(db, redis, clean_key, base)

    row = await _get_published_row(db, clean_key, locale)
    if row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Published content not found for '{clean_key}'.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    base = CmsBlockPublicRead(
        key=row.key,
        locale=row.locale,
        version=row.version,
        status=row.status,
        content=dict(row.content),
        published_at=row.published_at,
    )
    await redis.set(cache_key, base.model_dump_json(), ex=CMS_CACHE_TTL)
    return await _attach_live_cancellation_if_needed(db, redis, clean_key, base)


async def list_admin_cms_keys(
    db: AsyncSession, locale: str = Locale.EN.value
) -> list[CmsBlockAdminSummary]:
    stmt = (
        select(CmsBlock)
        .where(~CmsBlock.key.startswith("_", autoescape=True), CmsBlock.locale == locale)
        .order_by(CmsBlock.key.asc(), CmsBlock.version.desc())
    )
    rows = list((await db.execute(stmt)).scalars().all())
    by_key: dict[str, dict[str, Any]] = {}
    for row in rows:
        entry = by_key.setdefault(
            row.key,
            {
                "key": row.key,
                "locale": row.locale,
                "published_version": 0,
                "has_pending_draft": False,
                "published_at": None,
                "updated_at": row.updated_at,
                "published_content": {},
                "draft_content": None,
            },
        )
        if row.version == 0 and row.status == VersionedDocStatus.DRAFT.value:
            entry["has_pending_draft"] = True
            entry["draft_content"] = dict(row.content)
            entry["updated_at"] = row.updated_at
        elif row.status == VersionedDocStatus.PUBLISHED.value and row.version > entry["published_version"]:
            entry["published_version"] = row.version
            entry["published_at"] = row.published_at
            entry["published_content"] = dict(row.content)
            if entry["updated_at"] is None:
                entry["updated_at"] = row.updated_at
    summaries: list[CmsBlockAdminSummary] = []
    for v in by_key.values():
        draft_content = v.pop("draft_content")
        published_content = v.pop("published_content")
        effective_content = (
            dict(draft_content)
            if v["has_pending_draft"] and isinstance(draft_content, dict)
            else dict(published_content)
        )
        title_val = effective_content.get("title")
        body_html_val = effective_content.get("body_html")
        summaries.append(
            CmsBlockAdminSummary(
                **v,
                content=effective_content,
                draft_content=draft_content,
                title=str(title_val) if title_val is not None else None,
                body_html=str(body_html_val) if body_html_val is not None else None,
            )
        )
    return summaries


async def get_admin_cms_preview(
    db: AsyncSession,
    redis: Redis,
    key: str,
    locale: str = Locale.EN.value,
) -> CmsBlockPreviewResponse:
    clean_key = _validate_public_cms_key(key)
    draft_row = await _get_draft_row(db, clean_key, locale)
    pub_row = await _get_published_row(db, clean_key, locale)
    if draft_row is None and pub_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"CMS content '{clean_key}' not found.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    pub_content = dict(pub_row.content) if pub_row is not None else {}
    target_content = dict(draft_row.content) if draft_row is not None else pub_content
    diff = compute_diff(pub_content if pub_row else None, target_content)
    token = generate_confirmation_token("cms", f"{clean_key}:{locale}", target_content)
    preview = CmsBlockPublicRead(
        key=clean_key,
        locale=locale,
        version=(pub_row.version + 1) if (draft_row and pub_row) else (pub_row.version if pub_row else 1),
        status=VersionedDocStatus.DRAFT.value if draft_row else VersionedDocStatus.PUBLISHED.value,
        content=target_content,
        published_at=pub_row.published_at if pub_row else None,
    )
    preview = await _attach_live_cancellation_if_needed(db, redis, clean_key, preview)
    return CmsBlockPreviewResponse(
        key=clean_key,
        locale=locale,
        published_version=pub_row.version if pub_row else 0,
        has_pending_draft=draft_row is not None,
        preview=preview,
        diff_summary=diff,
        confirmation_token=token,
    )


async def save_cms_draft(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: str,
    content: dict[str, Any],
    locale: str = Locale.EN.value,
    ip: str | None = None,
    request_id: str | None = None,
) -> CmsBlockPreviewResponse:
    clean_key = _validate_public_cms_key(key)
    sanitized_content = _sanitize_cms_content(content)
    draft_row = await _get_draft_row(db, clean_key, locale)
    pub_row = await _get_published_row(db, clean_key, locale)
    before = dict(draft_row.content) if draft_row else (dict(pub_row.content) if pub_row else None)
    now = utc_now()
    if draft_row is None:
        draft_row = CmsBlock(
            key=clean_key,
            locale=locale,
            content=sanitized_content,
            version=0,
            status=VersionedDocStatus.DRAFT.value,
            updated_by=actor.id,
            updated_at=now,
        )
        db.add(draft_row)
    else:
        draft_row.content = sanitized_content
        draft_row.updated_by = actor.id
        draft_row.updated_at = now
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "cms.draft_save",
        "cms_block",
        clean_key,
        before=before,
        after=sanitized_content,
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    return await get_admin_cms_preview(db, redis, clean_key, locale=locale)


async def publish_cms_block(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: str,
    confirmation_token: str | None,
    change_note: str | None = None,
    locale: str = Locale.EN.value,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    clean_key = _validate_public_cms_key(key)
    draft_row = await _get_draft_row(db, clean_key, locale)
    pub_row = await _get_published_row(db, clean_key, locale)
    if draft_row is None and pub_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"CMS content '{clean_key}' has no draft or published version.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    raw_target = dict(draft_row.content) if draft_row else dict(pub_row.content)  # type: ignore[union-attr]
    verify_confirmation_token(
        confirmation_token, "cms", f"{clean_key}:{locale}", raw_target
    )
    target_content = _sanitize_cms_content(raw_target)

    prev_content = dict(pub_row.content) if pub_row else None
    diff = compute_diff(prev_content, target_content)
    next_version = await _get_max_version(db, clean_key, locale) + 1
    now = utc_now()

    if pub_row is not None:
        pub_row.status = VersionedDocStatus.ARCHIVED.value

    db.add(
        CmsBlock(
            key=clean_key,
            locale=locale,
            content=target_content,
            version=next_version,
            status=VersionedDocStatus.PUBLISHED.value,
            updated_by=actor.id,
            published_at=now,
        )
    )
    db.add(
        ContentVersion(
            content_key=clean_key,
            locale=locale,
            version=next_version,
            content=target_content,
            status=VersionedDocStatus.PUBLISHED.value,
            change_note=change_note,
            created_by=actor.id,
            created_at=now,
        )
    )
    if draft_row is not None:
        await db.execute(
            delete(CmsBlock).where(
                CmsBlock.key == clean_key,
                CmsBlock.locale == locale,
                CmsBlock.version == 0,
            )
        )
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "cms.publish",
        "cms_block",
        clean_key,
        before=prev_content,
        after={"version": next_version, "content": target_content},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=[f"{CMS_CACHE_PREFIX}{clean_key}", f"{CMS_CACHE_PREFIX}{clean_key}:{locale}"],
    )
    await emit_published_event(
        entity_type="cms",
        entity_id=clean_key,
        version=next_version,
        actor_id=actor.id,
        extra={"locale": locale},
    )
    return PublishReceipt(
        entity="cms_block",
        entity_id=clean_key,
        version=next_version,
        status=VersionedDocStatus.PUBLISHED.value,
        published_at=now,
        diff_summary=diff,
    )


async def list_cms_versions(
    db: AsyncSession, key: str, locale: str = Locale.EN.value
) -> list[CmsVersionItem]:
    clean_key = _validate_public_cms_key(key)
    stmt = (
        select(ContentVersion)
        .where(ContentVersion.content_key == clean_key, ContentVersion.locale == locale)
        .order_by(ContentVersion.version.desc())
    )
    rows = list((await db.execute(stmt)).scalars().all())
    return [
        CmsVersionItem(
            version=r.version,
            locale=r.locale,
            status=r.status,
            change_note=r.change_note,
            created_by=r.created_by,
            created_at=r.created_at,
            content=dict(r.content),
        )
        for r in rows
    ]


async def restore_cms_version(
    db: AsyncSession,
    redis: Redis,
    *,
    actor: User,
    key: str,
    version: int,
    locale: str = Locale.EN.value,
    ip: str | None = None,
    request_id: str | None = None,
) -> PublishReceipt:
    clean_key = _validate_public_cms_key(key)
    ver_row = (
        await db.execute(
            select(ContentVersion).where(
                ContentVersion.content_key == clean_key,
                ContentVersion.locale == locale,
                ContentVersion.version == version,
            )
        )
    ).scalar_one_or_none()
    if ver_row is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Version {version} not found for CMS key '{clean_key}'.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    pub_row = await _get_published_row(db, clean_key, locale)
    prev_content = dict(pub_row.content) if pub_row else None
    restored_content = dict(ver_row.content)
    diff = compute_diff(prev_content, restored_content)
    next_version = await _get_max_version(db, clean_key, locale) + 1
    now = utc_now()

    if pub_row is not None:
        pub_row.status = VersionedDocStatus.ARCHIVED.value
    db.add(
        CmsBlock(
            key=clean_key,
            locale=locale,
            content=restored_content,
            version=next_version,
            status=VersionedDocStatus.PUBLISHED.value,
            updated_by=actor.id,
            published_at=now,
        )
    )
    db.add(
        ContentVersion(
            content_key=clean_key,
            locale=locale,
            version=next_version,
            content=restored_content,
            status=VersionedDocStatus.PUBLISHED.value,
            change_note=f"Restored from version {version}",
            created_by=actor.id,
            created_at=now,
        )
    )
    await db.execute(
        delete(CmsBlock).where(
            CmsBlock.key == clean_key, CmsBlock.locale == locale, CmsBlock.version == 0
        )
    )
    await db.flush()
    await audit_service.log(
        db,
        actor,
        "cms.restore",
        "cms_block",
        clean_key,
        before=prev_content,
        after={"restored_from": version, "version": next_version, "content": restored_content},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await invalidate_caches(
        redis,
        exact_keys=[f"{CMS_CACHE_PREFIX}{clean_key}", f"{CMS_CACHE_PREFIX}{clean_key}:{locale}"],
    )
    await emit_published_event(
        entity_type="cms",
        entity_id=clean_key,
        version=next_version,
        actor_id=actor.id,
        extra={"locale": locale, "restored_from": version},
    )
    return PublishReceipt(
        entity="cms_block",
        entity_id=clean_key,
        version=next_version,
        status=VersionedDocStatus.PUBLISHED.value,
        published_at=now,
        diff_summary=diff,
    )
