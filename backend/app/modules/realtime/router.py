"""FastAPI router for short-lived stream token issuance and staff SSE stream."""

from fastapi import APIRouter, Depends, Header, Query, Request
from fastapi.responses import StreamingResponse
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.redis import get_redis
from app.modules.rbac.deps import StaffContext, get_staff_context
from app.modules.realtime import service
from app.modules.realtime.schemas import StreamTokenResponse

router = APIRouter(tags=["Realtime"])


@router.post(
    "/staff/stream/token",
    response_model=StreamTokenResponse,
    operation_id="staff_stream_token_create",
    summary="Issue a short-lived SSE stream token for browser EventSource authentication",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden (staff account required)"},
    },
)
async def create_stream_token(
    staff: StaffContext = Depends(get_staff_context),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
) -> StreamTokenResponse:
    """Mint a 120-second single-purpose token capturing staff RBAC permissions and venue scope."""
    return await service.issue_stream_token(redis, settings, staff=staff)


@router.get(
    "/staff/stream",
    operation_id="staff_stream_subscribe",
    summary="Subscribe to Server-Sent Events (SSE) for live staff queue, calendar, and payment updates",
    responses={
        200: {"description": "text/event-stream SSE stream"},
        401: {"description": "Unauthenticated or expired stream token"},
        403: {"description": "Forbidden"},
    },
)
async def staff_event_stream(
    request: Request,
    token: str | None = Query(default=None, description="Short-lived token from POST /staff/stream/token"),
    last_event_id_query: int | None = Query(default=None, alias="last_event_id"),
    max_events: int | None = Query(default=None, ge=1, le=100, include_in_schema=False),
    max_heartbeats: int | None = Query(default=None, ge=1, le=50, include_in_schema=False),
    last_event_id_header: str | None = Header(default=None, alias="Last-Event-ID"),
    authorization: str | None = Header(default=None, alias="Authorization"),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> StreamingResponse:
    """Stream permission-scoped realtime events over SSE with 20s heartbeats and Last-Event-ID resume."""
    identity = await service.authenticate_stream_connection(
        db=db,
        redis=redis,
        stream_token=token,
        authorization_header=authorization,
    )

    resolved_last_id = last_event_id_query
    if resolved_last_id is None and last_event_id_header:
        try:
            resolved_last_id = int(last_event_id_header.strip())
        except ValueError:
            resolved_last_id = None

    heartbeat_override = getattr(request.app.state, "sse_heartbeat_interval", None)
    hb_interval = (
        float(heartbeat_override)
        if heartbeat_override is not None
        else service.HEARTBEAT_INTERVAL_SECONDS
    )

    generator = service.staff_sse_event_generator(
        request=request,
        redis=redis,
        identity=identity,
        last_event_id=resolved_last_id,
        heartbeat_interval=hb_interval,
        max_events=max_events,
        max_heartbeats=max_heartbeats,
    )
    return StreamingResponse(
        generator,
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
