"""Service logic for renter private document vault and staff verification."""

import contextlib
import mimetypes
import re
import uuid
from pathlib import Path

from botocore.exceptions import ClientError
from fastapi import status
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import (
    DocumentKind,
    DocumentStatus,
    ErrorCode,
    PermissionCode,
    UserRoleType,
)
from app.core.errors import AppError
from app.core.models.auth import User
from app.core.models.bookings import Booking
from app.core.models.content import Document
from app.modules.audit import service as audit_service
from app.modules.documents.schemas import (
    DocumentDeleteResponse,
    DocumentPresignRequest,
    DocumentRead,
    DocumentRegisterRequest,
    StaffDocumentVerifyRequest,
)
from app.modules.media.schemas import MediaPresignResponse
from app.modules.rbac import service as rbac_service
from app.modules.rbac.deps import StaffContext

MAX_DOCUMENT_BYTES = 15 * 1024 * 1024

ALLOWED_DOCUMENT_MIMES: frozenset[str] = frozenset(
    {
        "application/pdf",
        "image/png",
        "image/jpeg",
        "image/webp",
        "application/msword",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    }
)

_EXT_TO_MIME: dict[str, str] = {
    ".pdf": "application/pdf",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
}

_FILENAME_CLEAN_RE = re.compile(r"[^a-zA-Z0-9._-]+")
_STAFF_DOC_VIEW_PERMS: frozenset[str] = frozenset(
    {
        PermissionCode.BOOKINGS_VIEW.value,
        PermissionCode.BOOKINGS_APPROVE.value,
        PermissionCode.USERS_VIEW.value,
        PermissionCode.USERS_MANAGE.value,
    }
)


def _safe_filename(name: str) -> str:
    cleaned = _FILENAME_CLEAN_RE.sub("_", Path(name.strip()).name).strip("._")
    return cleaned[:120] or "document.pdf"


def _normalize_doc_mime(raw_mime: str | None, filename: str | None = None) -> str:
    if raw_mime:
        mime = raw_mime.lower().strip().split(";")[0]
        if mime == "image/jpg":
            mime = "image/jpeg"
        elif mime == "pdf":
            mime = "application/pdf"
        if mime in ALLOWED_DOCUMENT_MIMES:
            return mime
        if mime != "application/octet-stream":
            raise AppError(
                ErrorCode.UPLOAD_INVALID,
                f"Unsupported document MIME type '{mime}'. Allowed: PDF, PNG, JPG, WEBP, DOC, DOCX.",
                details={"mime": mime, "allowed": sorted(ALLOWED_DOCUMENT_MIMES)},
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            )

    if filename:
        ext = Path(filename).suffix.lower()
        if ext in _EXT_TO_MIME:
            return _EXT_TO_MIME[ext]
        guessed, _ = mimetypes.guess_type(filename)
        if guessed and guessed in ALLOWED_DOCUMENT_MIMES:
            return guessed

    raise AppError(
        ErrorCode.UPLOAD_INVALID,
        "Unsupported document format. Allowed: PDF, PNG, JPG, WEBP, DOC, DOCX.",
        details={"allowed": sorted(ALLOWED_DOCUMENT_MIMES)},
        status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
    )


def _document_to_read(
    settings: Settings,
    doc: Document,
    *,
    staff_preview: bool = False,
) -> DocumentRead:
    base_api = f"{settings.public_base_url.rstrip('/')}{settings.api_prefix}"
    preview_path = (
        f"/staff/documents/{doc.id}/download"
        if staff_preview
        else f"/me/documents/{doc.id}/download"
    )
    return DocumentRead(
        id=doc.id,
        user_id=doc.user_id,
        booking_id=doc.booking_id,
        kind=doc.kind,
        file_name=doc.filename,
        filename=doc.filename,
        mime=doc.mime,
        size_bytes=doc.size,
        size=doc.size,
        status=doc.status,
        verified=doc.status == DocumentStatus.VERIFIED.value,
        rejection_reason=doc.rejection_reason,
        preview_url=f"{base_api}{preview_path}",
        created_at=doc.created_at,
        updated_at=doc.updated_at,
    )


async def _validate_optional_booking_ownership(
    db: AsyncSession,
    *,
    booking_id: uuid.UUID | None,
    user_id: uuid.UUID,
) -> None:
    if booking_id is None:
        return
    booking = (
        await db.execute(select(Booking).where(Booking.id == booking_id))
    ).scalar_one_or_none()
    if booking is None:
        raise AppError(ErrorCode.NOT_FOUND, "Booking not found.", status_code=status.HTTP_404_NOT_FOUND)
    if booking.user_id != user_id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You do not have permission to attach documents to this booking.",
            status_code=status.HTTP_403_FORBIDDEN,
        )


async def presign_document_upload(
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    payload: DocumentPresignRequest,
) -> MediaPresignResponse:
    mime = _normalize_doc_mime(payload.mime, payload.filename)
    if payload.size_bytes > MAX_DOCUMENT_BYTES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Document size exceeds 15 MB limit.",
            details={"size_bytes": payload.size_bytes, "max_bytes": MAX_DOCUMENT_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    safe_name = _safe_filename(payload.filename)
    key = f"private-docs/users/{user.id}/{new_uuid7()}_{safe_name}"
    presigned = await adapters.storage.presign_put(
        bucket=settings.s3_private_bucket,
        key=key,
        content_type=mime,
        expires_in=900,
    )
    return MediaPresignResponse(
        upload_url=presigned.upload_url,
        storage_key=presigned.storage_key,
        bucket=presigned.bucket,
        public_url=None,
        headers=presigned.headers,
        expires_in=presigned.expires_in,
    )


async def register_uploaded_document(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    payload: DocumentRegisterRequest,
) -> DocumentRead:
    clean_key = payload.storage_key.lstrip("/")
    expected_prefix = f"private-docs/users/{user.id}/"
    if (
        not clean_key.startswith(expected_prefix)
        or ".." in clean_key.split("/")
        or "\\" in clean_key
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Storage key does not belong to the authenticated user.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    try:
        head = await adapters.storage.head_object(
            bucket=settings.s3_private_bucket, key=clean_key
        )
    except Exception as exc:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded document object not found in private storage.",
            details={"storage_key": clean_key},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc

    actual_size = int(head.get("ContentLength") or payload.size_bytes or 0)
    if actual_size <= 0 or actual_size > MAX_DOCUMENT_BYTES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Document size must be between 1 byte and 15 MB.",
            details={"size_bytes": actual_size, "max_bytes": MAX_DOCUMENT_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    raw_leaf = clean_key.rsplit("/", 1)[-1]
    inferred_name = raw_leaf.split("_", 1)[1] if "_" in raw_leaf else raw_leaf
    filename = _safe_filename(payload.filename or inferred_name)
    mime = _normalize_doc_mime(
        payload.mime or str(head.get("ContentType") or ""),
        filename,
    )

    await _validate_optional_booking_ownership(
        db, booking_id=payload.booking_id, user_id=user.id
    )

    doc = Document(
        user_id=user.id,
        booking_id=payload.booking_id,
        kind=payload.kind.value,
        filename=filename,
        storage_key=clean_key,
        mime=mime,
        size=actual_size,
        status=DocumentStatus.PENDING.value,
    )
    db.add(doc)
    await db.commit()
    await db.refresh(doc)
    return _document_to_read(settings, doc)


async def upload_document_direct(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    raw_bytes: bytes,
    filename: str | None,
    content_type: str | None,
    kind: DocumentKind,
    booking_id: uuid.UUID | None = None,
) -> DocumentRead:
    if len(raw_bytes) == 0:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Uploaded document is empty.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    if len(raw_bytes) > MAX_DOCUMENT_BYTES:
        raise AppError(
            ErrorCode.UPLOAD_INVALID,
            "Document size exceeds 15 MB limit.",
            details={"size_bytes": len(raw_bytes), "max_bytes": MAX_DOCUMENT_BYTES},
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )

    safe_name = _safe_filename(filename or "document.pdf")
    mime = _normalize_doc_mime(content_type, safe_name)
    await _validate_optional_booking_ownership(db, booking_id=booking_id, user_id=user.id)

    storage_key = f"private-docs/users/{user.id}/{new_uuid7()}_{safe_name}"
    await adapters.storage.put_bytes(
        bucket=settings.s3_private_bucket,
        key=storage_key,
        data=raw_bytes,
        content_type=mime,
    )

    doc = Document(
        user_id=user.id,
        booking_id=booking_id,
        kind=kind.value,
        filename=safe_name,
        storage_key=storage_key,
        mime=mime,
        size=len(raw_bytes),
        status=DocumentStatus.PENDING.value,
    )
    db.add(doc)
    await db.commit()
    await db.refresh(doc)
    return _document_to_read(settings, doc)


async def list_my_documents(
    db: AsyncSession,
    *,
    settings: Settings,
    user: User,
) -> list[DocumentRead]:
    rows = list(
        (
            await db.execute(
                select(Document)
                .where(Document.user_id == user.id)
                .order_by(Document.created_at.desc(), Document.id.desc())
            )
        )
        .scalars()
        .all()
    )
    return [_document_to_read(settings, doc) for doc in rows]


async def _fetch_document_bytes(
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    doc: Document,
) -> tuple[str, str, bytes]:
    try:
        raw_bytes = await adapters.storage.get_bytes(
            bucket=settings.s3_private_bucket, key=doc.storage_key
        )
    except KeyError as exc:
        raise AppError(
            ErrorCode.NOT_FOUND,
            "Document binary not found in storage.",
            status_code=status.HTTP_404_NOT_FOUND,
        ) from exc
    except ClientError as exc:
        code = str(exc.response.get("Error", {}).get("Code", ""))
        if code in {"NoSuchKey", "NoSuchBucket", "404", "NotFound"}:
            raise AppError(
                ErrorCode.NOT_FOUND,
                "Document binary not found in storage.",
                status_code=status.HTTP_404_NOT_FOUND,
            ) from exc
        raise
    safe_dl = doc.filename.replace('"', "").replace("\r", "").replace("\n", "")
    return safe_dl or "document", doc.mime, raw_bytes


async def download_my_or_staff_document(
    db: AsyncSession,
    redis: Redis,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    document_id: uuid.UUID,
) -> tuple[str, str, bytes]:
    doc = (
        await db.execute(select(Document).where(Document.id == document_id))
    ).scalar_one_or_none()
    if doc is None:
        raise AppError(ErrorCode.NOT_FOUND, "Document not found.", status_code=status.HTTP_404_NOT_FOUND)

    if doc.user_id != user.id:
        allowed_staff = False
        if user.role_type == UserRoleType.STAFF.value:
            _roles, permissions, assigned_venue_ids = await rbac_service.get_effective_access(
                db, redis, user.id
            )
            if permissions & _STAFF_DOC_VIEW_PERMS:
                allowed_staff = True
                if doc.booking_id is not None and assigned_venue_ids is not None:
                    venue_id = (
                        await db.execute(
                            select(Booking.venue_id).where(Booking.id == doc.booking_id)
                        )
                    ).scalar_one_or_none()
                    if venue_id is not None and venue_id not in assigned_venue_ids:
                        allowed_staff = False
        if not allowed_staff:
            raise AppError(
                ErrorCode.FORBIDDEN,
                "You do not have permission to access this document.",
                status_code=status.HTTP_403_FORBIDDEN,
            )

    return await _fetch_document_bytes(adapters=adapters, settings=settings, doc=doc)


async def download_staff_document(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    staff: StaffContext,
    document_id: uuid.UUID,
) -> tuple[str, str, bytes]:
    doc = (
        await db.execute(select(Document).where(Document.id == document_id))
    ).scalar_one_or_none()
    if doc is None:
        raise AppError(ErrorCode.NOT_FOUND, "Document not found.", status_code=status.HTTP_404_NOT_FOUND)
    if doc.booking_id is not None:
        venue_id = (
            await db.execute(select(Booking.venue_id).where(Booking.id == doc.booking_id))
        ).scalar_one_or_none()
        if venue_id is not None:
            staff.assert_venue_access(venue_id)
    return await _fetch_document_bytes(adapters=adapters, settings=settings, doc=doc)


async def delete_my_document(
    db: AsyncSession,
    *,
    adapters: AdapterRegistry,
    settings: Settings,
    user: User,
    document_id: uuid.UUID,
) -> DocumentDeleteResponse:
    doc = (
        await db.execute(select(Document).where(Document.id == document_id))
    ).scalar_one_or_none()
    if doc is None:
        raise AppError(ErrorCode.NOT_FOUND, "Document not found.", status_code=status.HTTP_404_NOT_FOUND)
    if doc.user_id != user.id:
        raise AppError(
            ErrorCode.FORBIDDEN,
            "You do not have permission to delete this document.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    if doc.booking_id is not None:
        raise AppError(
            ErrorCode.CONFLICT,
            "Cannot delete a document that is already attached to a booking.",
            status_code=status.HTTP_409_CONFLICT,
        )

    with contextlib.suppress(Exception):
        await adapters.storage.delete_object(
            bucket=settings.s3_private_bucket, key=doc.storage_key
        )

    await db.delete(doc)
    await db.commit()
    return DocumentDeleteResponse(id=document_id)


async def verify_staff_document(
    db: AsyncSession,
    *,
    settings: Settings,
    staff: StaffContext,
    document_id: uuid.UUID,
    payload: StaffDocumentVerifyRequest,
    ip: str | None = None,
    request_id: str | None = None,
) -> DocumentRead:
    doc = (
        await db.execute(select(Document).where(Document.id == document_id))
    ).scalar_one_or_none()
    if doc is None:
        raise AppError(ErrorCode.NOT_FOUND, "Document not found.", status_code=status.HTTP_404_NOT_FOUND)
    if doc.booking_id is not None:
        venue_id = (
            await db.execute(select(Booking.venue_id).where(Booking.id == doc.booking_id))
        ).scalar_one_or_none()
        if venue_id is not None:
            staff.assert_venue_access(venue_id)

    before_status = doc.status
    doc.status = (
        DocumentStatus.VERIFIED.value
        if payload.verified
        else DocumentStatus.REJECTED.value
    )
    doc.reviewed_by = staff.user.id
    doc.rejection_reason = (
        None
        if payload.verified
        else (payload.note.strip() if payload.note and payload.note.strip() else "Rejected by staff")
    )

    await audit_service.log(
        db,
        staff.user,
        "document.verify" if payload.verified else "document.reject",
        "document",
        doc.id,
        before={"status": before_status},
        after={"status": doc.status, "rejection_reason": doc.rejection_reason},
        ip=ip,
        request_id=request_id,
    )
    await db.commit()
    await db.refresh(doc)
    return _document_to_read(settings, doc, staff_preview=True)
