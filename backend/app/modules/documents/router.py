"""FastAPI routers for renter private document vault and staff verification."""

import uuid

from fastapi import APIRouter, Depends, File, Form, Request, Response, UploadFile, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import DocumentKind, PermissionCode
from app.core.models.auth import User
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user
from app.modules.documents import service
from app.modules.documents.schemas import (
    DocumentDeleteResponse,
    DocumentPresignRequest,
    DocumentRead,
    DocumentRegisterRequest,
    StaffDocumentVerifyRequest,
)
from app.modules.media.schemas import MediaPresignResponse
from app.modules.rbac.deps import StaffContext, require_any_permission

me_router = APIRouter(prefix="/me/documents", tags=["Renter Documents"])
staff_router = APIRouter(prefix="/staff/documents", tags=["Staff Documents"])


@me_router.post("/presign", response_model=MediaPresignResponse)
async def presign_my_document(
    payload: DocumentPresignRequest,
    user: User = Depends(get_current_user),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> MediaPresignResponse:
    """Issue a SigV4 presigned PUT URL scoped to the user's private document prefix."""
    return await service.presign_document_upload(
        adapters=adapters, settings=settings, user=user, payload=payload
    )


@me_router.post("", response_model=DocumentRead, status_code=status.HTTP_201_CREATED)
async def register_my_document(
    payload: DocumentRegisterRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> DocumentRead:
    """Register a presigned private document upload and create a Document record."""
    return await service.register_uploaded_document(
        db, adapters=adapters, settings=settings, user=user, payload=payload
    )


@me_router.post("/upload", response_model=DocumentRead, status_code=status.HTTP_201_CREATED)
async def upload_my_document_direct(
    file: UploadFile = File(...),
    kind: DocumentKind = Form(DocumentKind.OTHER),
    booking_id: uuid.UUID | None = Form(None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> DocumentRead:
    """Single-hop multipart private document upload into s3_private_bucket."""
    raw_bytes = await file.read(service.MAX_DOCUMENT_BYTES + 1)
    return await service.upload_document_direct(
        db,
        adapters=adapters,
        settings=settings,
        user=user,
        raw_bytes=raw_bytes,
        filename=file.filename,
        content_type=file.content_type,
        kind=kind,
        booking_id=booking_id,
    )


@me_router.get("", response_model=list[DocumentRead])
async def list_my_documents(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> list[DocumentRead]:
    """List current user's uploaded private documents."""
    return await service.list_my_documents(db, settings=settings, user=user)


@me_router.get("/{document_id}/download")
async def download_my_document(
    document_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> Response:
    """Stream raw private document bytes if caller is owner or authorized staff."""
    filename, mime, raw_bytes = await service.download_my_or_staff_document(
        db,
        redis,
        adapters=adapters,
        settings=settings,
        user=user,
        document_id=document_id,
    )
    return Response(
        content=raw_bytes,
        media_type=mime,
        headers={
            "Content-Disposition": f'inline; filename="{filename}"',
            "Cache-Control": "private, max-age=300",
        },
    )


@me_router.delete("/{document_id}", response_model=DocumentDeleteResponse)
async def delete_my_document(
    document_id: uuid.UUID,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> DocumentDeleteResponse:
    """Delete an unattached private document owned by the current user."""
    return await service.delete_my_document(
        db, adapters=adapters, settings=settings, user=user, document_id=document_id
    )


@staff_router.get("/{document_id}/download")
async def download_staff_document(
    document_id: uuid.UUID,
    staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.BOOKINGS_VIEW,
            PermissionCode.BOOKINGS_APPROVE,
            PermissionCode.USERS_VIEW,
            PermissionCode.USERS_MANAGE,
        )
    ),
    db: AsyncSession = Depends(get_db),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> Response:
    """Stream private document bytes for authorized staff preview."""
    filename, mime, raw_bytes = await service.download_staff_document(
        db,
        adapters=adapters,
        settings=settings,
        staff=staff,
        document_id=document_id,
    )
    return Response(
        content=raw_bytes,
        media_type=mime,
        headers={
            "Content-Disposition": f'inline; filename="{filename}"',
            "Cache-Control": "private, max-age=300",
        },
    )


@staff_router.patch("/{document_id}", response_model=DocumentRead)
async def verify_staff_document(
    document_id: uuid.UUID,
    payload: StaffDocumentVerifyRequest,
    request: Request,
    staff: StaffContext = Depends(
        require_any_permission(
            PermissionCode.BOOKINGS_APPROVE,
            PermissionCode.USERS_MANAGE,
        )
    ),
    db: AsyncSession = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> DocumentRead:
    """Mark a renter document verified or rejected with optional audit note."""
    return await service.verify_staff_document(
        db,
        settings=settings,
        staff=staff,
        document_id=document_id,
        payload=payload,
        ip=getattr(request.state, "client_ip", None),
        request_id=getattr(request.state, "request_id", None),
    )
