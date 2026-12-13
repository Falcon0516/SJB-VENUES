"""Generic draft, preview, publish, versioning, restore, sanitizer, and safe-delete engine."""

import hashlib
import hmac
import html
import json
import re
import uuid
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from datetime import datetime
from html.parser import HTMLParser
from typing import Any, Literal

from fastapi import status
from pydantic import BaseModel
from redis.asyncio import Redis
from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.core.enums import ErrorCode, Locale, VersionedDocStatus
from app.core.errors import AppError
from app.core.events import DomainEvent, event_bus
from app.core.models.auth import User
from app.core.models.content import CmsBlock, ContentVersion
from app.core.time import utc_now
from app.modules.audit import service as audit_service

_ALLOWED_HTML_TAGS = frozenset(
    {
        "p",
        "br",
        "strong",
        "b",
        "em",
        "i",
        "u",
        "ul",
        "ol",
        "li",
        "h3",
        "h4",
        "blockquote",
        "a",
    }
)
_VOID_HTML_TAGS = frozenset({"br"})
_DROP_HTML_SUBTREE_TAGS = frozenset(
    {
        "script",
        "style",
        "iframe",
        "object",
        "embed",
        "svg",
        "math",
        "form",
        "input",
        "button",
        "textarea",
        "select",
    }
)
_SAFE_URL_RE = re.compile(r"^(https?://|mailto:|/)", re.IGNORECASE)

_ALLOWED_SVG_TAGS = frozenset(
    {
        "svg",
        "g",
        "path",
        "circle",
        "rect",
        "line",
        "polyline",
        "polygon",
        "ellipse",
        "defs",
        "title",
        "desc",
    }
)
_ALLOWED_SVG_ATTRS = frozenset(
    {
        "viewbox",
        "width",
        "height",
        "fill",
        "stroke",
        "stroke-width",
        "stroke-linecap",
        "stroke-linejoin",
        "stroke-dasharray",
        "stroke-opacity",
        "fill-opacity",
        "opacity",
        "d",
        "cx",
        "cy",
        "r",
        "rx",
        "ry",
        "x",
        "y",
        "x1",
        "y1",
        "x2",
        "y2",
        "points",
        "transform",
        "xmlns",
    }
)
_UNSAFE_STYLE_RE = re.compile(r"(url\s*\(|expression\s*\(|javascript:)", re.IGNORECASE)


class _StrictHTMLSanitizer(HTMLParser):
    """Allow-list HTML sanitizer stripping scripts, event handlers, and unsafe URLs."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._parts: list[str] = []
        self._drop_depth = 0

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        lower = tag.lower()
        if lower in _DROP_HTML_SUBTREE_TAGS:
            self._drop_depth += 1
            return
        if self._drop_depth > 0 or lower not in _ALLOWED_HTML_TAGS:
            return

        if lower == "a":
            attr_map = {k.lower(): (v or "").strip() for k, v in attrs}
            href = attr_map.get("href", "")
            # Strip whitespace/control chars before checking scheme
            cleaned_href = re.sub(r"[\x00-\x20]+", "", href)
            rendered_attrs: list[str] = []
            if cleaned_href and _SAFE_URL_RE.match(cleaned_href):
                rendered_attrs.append(f'href="{html.escape(href, quote=True)}"')
                rendered_attrs.append('rel="noopener noreferrer"')
            title = attr_map.get("title")
            if title:
                rendered_attrs.append(f'title="{html.escape(title, quote=True)}"')
            attr_str = (" " + " ".join(rendered_attrs)) if rendered_attrs else ""
            self._parts.append(f"<a{attr_str}>")
            return

        if lower in _VOID_HTML_TAGS:
            self._parts.append(f"<{lower} />")
        else:
            self._parts.append(f"<{lower}>")

    def handle_endtag(self, tag: str) -> None:
        lower = tag.lower()
        if lower in _DROP_HTML_SUBTREE_TAGS:
            if self._drop_depth > 0:
                self._drop_depth -= 1
            return
        if self._drop_depth > 0 or lower not in _ALLOWED_HTML_TAGS or lower in _VOID_HTML_TAGS:
            return
        self._parts.append(f"</{lower}>")

    def handle_data(self, data: str) -> None:
        if self._drop_depth == 0:
            self._parts.append(html.escape(data, quote=False))

    def get_html(self) -> str:
        return "".join(self._parts).strip()


def sanitize_html(raw: str) -> str:
    """Sanitise rich-text HTML down to a strict safe subset of formatting tags."""
    if not raw:
        return ""
    parser = _StrictHTMLSanitizer()
    parser.feed(raw)
    parser.close()
    return parser.get_html()


def _strip_xml_ns(tag: str) -> str:
    if "}" in tag:
        return tag.split("}", 1)[1]
    return tag


def _sanitize_svg_element(el: ET.Element) -> ET.Element | None:
    tag_name = _strip_xml_ns(el.tag).lower()
    if tag_name not in _ALLOWED_SVG_TAGS:
        return None

    clean_el = ET.Element(tag_name)
    for attr_key, attr_val in el.attrib.items():
        clean_key = _strip_xml_ns(attr_key).lower()
        if clean_key.startswith("on"):
            continue
        if clean_key not in _ALLOWED_SVG_ATTRS:
            continue
        if _UNSAFE_STYLE_RE.search(attr_val):
            continue
        clean_el.set(attr_key if clean_key != "xmlns" else "xmlns", attr_val)

    if el.text and tag_name in {"title", "desc"}:
        clean_el.text = el.text

    for child in el:
        sanitized_child = _sanitize_svg_element(child)
        if sanitized_child is not None:
            clean_el.append(sanitized_child)
    return clean_el


def sanitize_svg(raw: str) -> str:
    """Validate and sanitise uploaded inline SVG icons (strips scripts, handlers, foreignObject)."""
    stripped = raw.strip()
    if not stripped or "<!DOCTYPE" in stripped.upper() or "<!ENTITY" in stripped.upper():
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Invalid or unsafe SVG markup.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    try:
        root = ET.fromstring(stripped)
    except ET.ParseError as exc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Malformed SVG XML.",
            details={"error": str(exc)},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    if _strip_xml_ns(root.tag).lower() != "svg":
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Uploaded icon must have an <svg> root element.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    clean_root = _sanitize_svg_element(root)
    if clean_root is None:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "SVG root failed sanitisation.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if "xmlns" not in clean_root.attrib:
        clean_root.set("xmlns", "http://www.w3.org/2000/svg")
    return ET.tostring(clean_root, encoding="unicode")


class FieldDiff(BaseModel):
    field: str
    change_type: Literal["added", "removed", "modified"]
    before: Any = None
    after: Any = None


class VersionHistoryItem(BaseModel):
    version: int
    status: str
    change_note: str | None = None
    created_by: uuid.UUID | None = None
    created_at: datetime
    snapshot: dict[str, Any]


class PublishReceipt(BaseModel):
    entity: str
    entity_id: str
    version: int
    status: str
    published_at: datetime
    diff_summary: list[FieldDiff]


class ArchiveOrDeleteResult(BaseModel):
    status: Literal["ARCHIVED", "DELETED"]
    entity: str
    entity_id: str
    reference_count: int
    archived_at: datetime | None = None


def canonical_json_hash(payload: dict[str, Any]) -> str:
    raw = json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def compute_diff(
    before: dict[str, Any] | None,
    after: dict[str, Any],
    *,
    ignore_keys: set[str] | None = None,
) -> list[FieldDiff]:
    """Compute a sorted field-by-field diff summary between two JSON snapshots."""
    ignored = ignore_keys or set()
    prev = before or {}
    all_keys = sorted((set(prev.keys()) | set(after.keys())) - ignored)
    diffs: list[FieldDiff] = []
    for key in all_keys:
        in_prev = key in prev
        in_after = key in after
        if not in_prev and in_after:
            diffs.append(FieldDiff(field=key, change_type="added", before=None, after=after[key]))
        elif in_prev and not in_after:
            diffs.append(FieldDiff(field=key, change_type="removed", before=prev[key], after=None))
        elif prev[key] != after[key]:
            diffs.append(
                FieldDiff(field=key, change_type="modified", before=prev[key], after=after[key])
            )
    return diffs


def generate_confirmation_token(
    entity_type: str,
    entity_id: str,
    snapshot: dict[str, Any],
    secret_key: str | None = None,
) -> str:
    """Create a deterministic HMAC confirmation token bound to the current draft snapshot."""
    secret = (secret_key or get_settings().secret_key).encode("utf-8")
    msg = f"{entity_type}:{entity_id}:{canonical_json_hash(snapshot)}".encode()
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()


def verify_confirmation_token(
    token: str | None,
    entity_type: str,
    entity_id: str,
    snapshot: dict[str, Any],
    secret_key: str | None = None,
) -> None:
    """Require a valid confirmation token matching the current draft snapshot."""
    if not token:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Confirmation token is required to publish.",
            details={"entity": entity_type, "entity_id": entity_id},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    expected = generate_confirmation_token(entity_type, entity_id, snapshot, secret_key=secret_key)
    if not hmac.compare_digest(token, expected):
        raise AppError(
            ErrorCode.VERSION_CONFLICT,
            "Publish confirmation token is invalid or stale. Preview the draft and try again.",
            details={"entity": entity_type, "entity_id": entity_id},
            status_code=status.HTTP_409_CONFLICT,
        )


async def invalidate_caches(
    redis: Redis | None,
    *,
    exact_keys: list[str] | None = None,
    prefixes: list[str] | None = None,
) -> None:
    """Invalidate explicit Redis keys and wildcard key prefixes."""
    if redis is None:
        return
    keys_to_delete: list[str] = list(exact_keys or [])
    for prefix in prefixes or []:
        async for key in redis.scan_iter(match=f"{prefix}*"):
            keys_to_delete.append(str(key))
    if keys_to_delete:
        await redis.delete(*set(keys_to_delete))


async def emit_published_event(
    *,
    entity_type: str,
    entity_id: str,
    version: int,
    actor_id: uuid.UUID | None,
    extra: dict[str, Any] | None = None,
) -> None:
    payload: dict[str, Any] = {
        "entity": entity_type,
        "entity_id": entity_id,
        "version": version,
    }
    if extra:
        payload.update(extra)
    await event_bus.publish(
        DomainEvent(
            name=f"{entity_type}.published",
            payload=payload,
            actor_id=actor_id,
            publish_realtime=True,
        )
    )


def entity_storage_key(entity_type: str, entity_id: uuid.UUID | str) -> str:
    """Internal CMS storage key namespace for versioned entity snapshots."""
    return f"_entity:{entity_type}:{entity_id}"


@dataclass(slots=True)
class DraftBundle:
    entity_type: str
    entity_id: str
    draft_snapshot: dict[str, Any]
    published_snapshot: dict[str, Any] | None
    published_version: int
    has_pending_draft: bool
    diff_summary: list[FieldDiff]
    confirmation_token: str
    updated_at: datetime | None = None


class EntityPublishingService:
    """Shared draft/preview/publish/version/restore service backed by cms_blocks & content_versions."""

    @staticmethod
    async def get_draft_row(
        db: AsyncSession, storage_key: str, locale: str = Locale.EN.value
    ) -> CmsBlock | None:
        stmt = select(CmsBlock).where(
            CmsBlock.key == storage_key,
            CmsBlock.locale == locale,
            CmsBlock.version == 0,
        )
        return (await db.execute(stmt)).scalar_one_or_none()

    @staticmethod
    async def get_published_row(
        db: AsyncSession, storage_key: str, locale: str = Locale.EN.value
    ) -> CmsBlock | None:
        stmt = (
            select(CmsBlock)
            .where(
                CmsBlock.key == storage_key,
                CmsBlock.locale == locale,
                CmsBlock.status == VersionedDocStatus.PUBLISHED.value,
                CmsBlock.version > 0,
            )
            .order_by(CmsBlock.version.desc())
        )
        return (await db.execute(stmt)).scalars().first()

    @staticmethod
    async def get_max_version(
        db: AsyncSession, storage_key: str, locale: str = Locale.EN.value
    ) -> int:
        stmt_blocks = select(func.coalesce(func.max(CmsBlock.version), 0)).where(
            CmsBlock.key == storage_key,
            CmsBlock.locale == locale,
        )
        stmt_hist = select(func.coalesce(func.max(ContentVersion.version), 0)).where(
            ContentVersion.content_key == storage_key,
            ContentVersion.locale == locale,
        )
        max_b = int((await db.execute(stmt_blocks)).scalar_one() or 0)
        max_h = int((await db.execute(stmt_hist)).scalar_one() or 0)
        return max(max_b, max_h)

    @classmethod
    async def save_draft(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        snapshot: dict[str, Any],
        actor: User | None,
        locale: str = Locale.EN.value,
        fallback_published: dict[str, Any] | None = None,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> DraftBundle:
        storage_key = entity_storage_key(entity_type, entity_id)
        draft_row = await cls.get_draft_row(db, storage_key, locale=locale)
        published_row = await cls.get_published_row(db, storage_key, locale=locale)
        published_snapshot = (
            dict(published_row.content) if published_row is not None else fallback_published
        )
        before_draft = dict(draft_row.content) if draft_row is not None else published_snapshot

        now = utc_now()
        if draft_row is None:
            draft_row = CmsBlock(
                key=storage_key,
                locale=locale,
                content=snapshot,
                version=0,
                status=VersionedDocStatus.DRAFT.value,
                updated_by=actor.id if actor else None,
                updated_at=now,
            )
            db.add(draft_row)
        else:
            draft_row.content = snapshot
            draft_row.status = VersionedDocStatus.DRAFT.value
            draft_row.updated_by = actor.id if actor else None
            draft_row.updated_at = now
        await db.flush()

        if actor is not None:
            await audit_service.log(
                db,
                actor,
                f"{entity_type}.draft_save",
                entity_type,
                entity_id,
                before=before_draft,
                after=snapshot,
                ip=ip,
                request_id=request_id,
            )

        diff = compute_diff(published_snapshot, snapshot)
        token = generate_confirmation_token(entity_type, entity_id, snapshot)
        return DraftBundle(
            entity_type=entity_type,
            entity_id=entity_id,
            draft_snapshot=snapshot,
            published_snapshot=published_snapshot,
            published_version=published_row.version if published_row is not None else 0,
            has_pending_draft=True,
            diff_summary=diff,
            confirmation_token=token,
            updated_at=draft_row.updated_at,
        )

    @classmethod
    async def get_preview(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        fallback_snapshot: dict[str, Any],
        locale: str = Locale.EN.value,
    ) -> DraftBundle:
        storage_key = entity_storage_key(entity_type, entity_id)
        draft_row = await cls.get_draft_row(db, storage_key, locale=locale)
        published_row = await cls.get_published_row(db, storage_key, locale=locale)
        published_snapshot = (
            dict(published_row.content) if published_row is not None else fallback_snapshot
        )
        has_draft = draft_row is not None
        active_snapshot = dict(draft_row.content) if draft_row is not None else published_snapshot
        diff = compute_diff(published_snapshot, active_snapshot)
        token = generate_confirmation_token(entity_type, entity_id, active_snapshot)
        return DraftBundle(
            entity_type=entity_type,
            entity_id=entity_id,
            draft_snapshot=active_snapshot,
            published_snapshot=published_snapshot,
            published_version=published_row.version if published_row is not None else 0,
            has_pending_draft=has_draft,
            diff_summary=diff,
            confirmation_token=token,
            updated_at=draft_row.updated_at if draft_row is not None else None,
        )

    @classmethod
    async def publish_draft(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        confirmation_token: str | None,
        actor: User | None,
        fallback_snapshot: dict[str, Any],
        change_note: str | None = None,
        locale: str = Locale.EN.value,
        redis: Redis | None = None,
        cache_keys: list[str] | None = None,
        cache_prefixes: list[str] | None = None,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> tuple[dict[str, Any], PublishReceipt]:
        storage_key = entity_storage_key(entity_type, entity_id)
        draft_row = await cls.get_draft_row(db, storage_key, locale=locale)
        published_row = await cls.get_published_row(db, storage_key, locale=locale)

        published_snapshot = (
            dict(published_row.content) if published_row is not None else fallback_snapshot
        )
        target_snapshot = dict(draft_row.content) if draft_row is not None else fallback_snapshot
        verify_confirmation_token(confirmation_token, entity_type, entity_id, target_snapshot)

        diff = compute_diff(published_snapshot if published_row is not None else None, target_snapshot)
        next_version = await cls.get_max_version(db, storage_key, locale=locale) + 1
        now = utc_now()

        if published_row is not None:
            published_row.status = VersionedDocStatus.ARCHIVED.value

        new_published = CmsBlock(
            key=storage_key,
            locale=locale,
            content=target_snapshot,
            version=next_version,
            status=VersionedDocStatus.PUBLISHED.value,
            updated_by=actor.id if actor else None,
            published_at=now,
        )
        db.add(new_published)
        db.add(
            ContentVersion(
                content_key=storage_key,
                locale=locale,
                version=next_version,
                content=target_snapshot,
                status=VersionedDocStatus.PUBLISHED.value,
                change_note=change_note,
                created_by=actor.id if actor else None,
                created_at=now,
            )
        )
        if draft_row is not None:
            await db.execute(
                delete(CmsBlock).where(
                    CmsBlock.key == storage_key,
                    CmsBlock.locale == locale,
                    CmsBlock.version == 0,
                )
            )
        await db.flush()

        if actor is not None:
            await audit_service.log(
                db,
                actor,
                f"{entity_type}.publish",
                entity_type,
                entity_id,
                before=published_snapshot if published_row is not None else None,
                after={
                    "version": next_version,
                    "snapshot": target_snapshot,
                    "diff_count": len(diff),
                },
                ip=ip,
                request_id=request_id,
            )

        await invalidate_caches(redis, exact_keys=cache_keys, prefixes=cache_prefixes)
        await emit_published_event(
            entity_type=entity_type,
            entity_id=entity_id,
            version=next_version,
            actor_id=actor.id if actor else None,
        )

        receipt = PublishReceipt(
            entity=entity_type,
            entity_id=entity_id,
            version=next_version,
            status=VersionedDocStatus.PUBLISHED.value,
            published_at=now,
            diff_summary=diff,
        )
        return target_snapshot, receipt

    @classmethod
    async def list_versions(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        locale: str = Locale.EN.value,
    ) -> list[VersionHistoryItem]:
        storage_key = entity_storage_key(entity_type, entity_id)
        stmt = (
            select(ContentVersion)
            .where(
                ContentVersion.content_key == storage_key,
                ContentVersion.locale == locale,
            )
            .order_by(ContentVersion.version.desc())
        )
        rows = list((await db.execute(stmt)).scalars().all())
        return [
            VersionHistoryItem(
                version=r.version,
                status=r.status,
                change_note=r.change_note,
                created_by=r.created_by,
                created_at=r.created_at,
                snapshot=dict(r.content),
            )
            for r in rows
        ]

    @classmethod
    async def restore_version(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        target_version: int,
        actor: User | None,
        locale: str = Locale.EN.value,
        redis: Redis | None = None,
        cache_keys: list[str] | None = None,
        cache_prefixes: list[str] | None = None,
        ip: str | None = None,
        request_id: str | None = None,
    ) -> tuple[dict[str, Any], PublishReceipt]:
        storage_key = entity_storage_key(entity_type, entity_id)
        ver_row = (
            await db.execute(
                select(ContentVersion).where(
                    ContentVersion.content_key == storage_key,
                    ContentVersion.locale == locale,
                    ContentVersion.version == target_version,
                )
            )
        ).scalar_one_or_none()
        if ver_row is None:
            raise AppError(
                ErrorCode.NOT_FOUND,
                f"Version {target_version} not found for {entity_type} '{entity_id}'.",
                status_code=status.HTTP_404_NOT_FOUND,
            )

        restored_snapshot = dict(ver_row.content)
        published_row = await cls.get_published_row(db, storage_key, locale=locale)
        prev_snapshot = dict(published_row.content) if published_row is not None else None
        diff = compute_diff(prev_snapshot, restored_snapshot)
        next_version = await cls.get_max_version(db, storage_key, locale=locale) + 1
        now = utc_now()

        if published_row is not None:
            published_row.status = VersionedDocStatus.ARCHIVED.value

        db.add(
            CmsBlock(
                key=storage_key,
                locale=locale,
                content=restored_snapshot,
                version=next_version,
                status=VersionedDocStatus.PUBLISHED.value,
                updated_by=actor.id if actor else None,
                published_at=now,
            )
        )
        db.add(
            ContentVersion(
                content_key=storage_key,
                locale=locale,
                version=next_version,
                content=restored_snapshot,
                status=VersionedDocStatus.PUBLISHED.value,
                change_note=f"Restored from version {target_version}",
                created_by=actor.id if actor else None,
                created_at=now,
            )
        )
        await db.execute(
            delete(CmsBlock).where(
                CmsBlock.key == storage_key,
                CmsBlock.locale == locale,
                CmsBlock.version == 0,
            )
        )
        await db.flush()

        if actor is not None:
            await audit_service.log(
                db,
                actor,
                f"{entity_type}.restore",
                entity_type,
                entity_id,
                before=prev_snapshot,
                after={
                    "restored_from_version": target_version,
                    "new_version": next_version,
                    "snapshot": restored_snapshot,
                },
                ip=ip,
                request_id=request_id,
            )

        await invalidate_caches(redis, exact_keys=cache_keys, prefixes=cache_prefixes)
        await emit_published_event(
            entity_type=entity_type,
            entity_id=entity_id,
            version=next_version,
            actor_id=actor.id if actor else None,
            extra={"restored_from": target_version},
        )
        return restored_snapshot, PublishReceipt(
            entity=entity_type,
            entity_id=entity_id,
            version=next_version,
            status=VersionedDocStatus.PUBLISHED.value,
            published_at=now,
            diff_summary=diff,
        )

    @classmethod
    async def sync_published_snapshot(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        snapshot: dict[str, Any],
        actor: User | None = None,
        locale: str = Locale.EN.value,
        create_if_missing: bool = False,
    ) -> None:
        """Update the active published snapshot in cms_blocks (or create v1 if requested)."""
        storage_key = entity_storage_key(entity_type, entity_id)
        pub_row = await cls.get_published_row(db, storage_key, locale=locale)
        if pub_row is not None:
            pub_row.content = snapshot
            if actor is not None:
                pub_row.updated_by = actor.id
            pub_row.updated_at = utc_now()
            await db.flush()
        elif create_if_missing:
            await cls.record_initial_version(
                db,
                entity_type=entity_type,
                entity_id=entity_id,
                snapshot=snapshot,
                actor=actor,
                locale=locale,
                status_val=VersionedDocStatus.PUBLISHED,
            )

    @classmethod
    async def record_initial_version(
        cls,
        db: AsyncSession,
        *,
        entity_type: str,
        entity_id: str,
        snapshot: dict[str, Any],
        actor: User | None,
        status_val: VersionedDocStatus = VersionedDocStatus.PUBLISHED,
        change_note: str = "Initial version",
        locale: str = Locale.EN.value,
    ) -> int:
        storage_key = entity_storage_key(entity_type, entity_id)
        existing_pub = await cls.get_published_row(db, storage_key, locale=locale)
        if existing_pub is not None:
            return existing_pub.version
        now = utc_now()
        if status_val == VersionedDocStatus.DRAFT:
            existing_draft = await cls.get_draft_row(db, storage_key, locale=locale)
            if existing_draft is None:
                db.add(
                    CmsBlock(
                        key=storage_key,
                        locale=locale,
                        content=snapshot,
                        version=0,
                        status=VersionedDocStatus.DRAFT.value,
                        updated_by=actor.id if actor else None,
                        updated_at=now,
                    )
                )
                await db.flush()
            return 0

        db.add(
            CmsBlock(
                key=storage_key,
                locale=locale,
                content=snapshot,
                version=1,
                status=VersionedDocStatus.PUBLISHED.value,
                updated_by=actor.id if actor else None,
                published_at=now,
            )
        )
        db.add(
            ContentVersion(
                content_key=storage_key,
                locale=locale,
                version=1,
                content=snapshot,
                status=VersionedDocStatus.PUBLISHED.value,
                change_note=change_note,
                created_by=actor.id if actor else None,
                created_at=now,
            )
        )
        await db.flush()
        return 1
