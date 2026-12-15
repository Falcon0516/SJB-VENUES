"""FastAPI router for Principal/Staff AI decision support and calendar summarization."""

from fastapi import APIRouter, Depends
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.redis import get_redis
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.staff_ai import service
from app.modules.staff_ai.schemas import (
    StaffAiAskRequest,
    StaffAiAskResponse,
    StaffAiSummarizeRequest,
    StaffAiSummarizeResponse,
)

router = APIRouter(prefix="/staff/ai", tags=["Staff AI"])


@router.post(
    "/ask",
    response_model=StaffAiAskResponse,
    operation_id="staff_ai_ask",
    summary="Principal & staff live-DB AI decision support assistant",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
        422: {"description": "Validation error"},
    },
)
async def staff_ai_ask(
    payload: StaffAiAskRequest,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> StaffAiAskResponse:
    """Answer staff/Principal scheduling, booking verification, and user track-record queries from live DB facts."""
    return await service.ask_staff_ai(
        db,
        redis,
        adapters,
        staff=staff,
        payload=payload,
    )


@router.post(
    "/summarize",
    response_model=StaffAiSummarizeResponse,
    operation_id="staff_ai_summarize",
    summary="Summarize IST day or month bookings, blocks, and open availability",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
        422: {"description": "Validation error"},
    },
)
async def staff_ai_summarize(
    payload: StaffAiSummarizeRequest,
    staff: StaffContext = Depends(require_permission(PermissionCode.BOOKINGS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> StaffAiSummarizeResponse:
    """Summarize a day or month in IST with real counts, highlights, open slots, and visual blocks."""
    return await service.summarize_staff_calendar(
        db,
        redis,
        adapters,
        staff=staff,
        payload=payload,
    )
