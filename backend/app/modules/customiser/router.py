"""FastAPI router for AI/rule-based venue customiser and history deletion."""

from fastapi import APIRouter, Depends, Request, status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.models.auth import User
from app.core.rate_limit import consume_rate_limit
from app.core.redis import get_redis
from app.modules.auth.deps import get_current_user, get_optional_user
from app.modules.customiser import service
from app.modules.customiser.schemas import (
    CustomiserAskRequest,
    CustomiserAskResponse,
    CustomiserHistoryDeleteResponse,
    CustomiserParseRequest,
    CustomiserParseResponse,
    CustomiserRecommendRequest,
    CustomiserRecommendResponse,
)

router = APIRouter(tags=["Customiser"])


async def _customiser_rate_limit(
    request: Request,
    redis: Redis = Depends(get_redis),
    user: User | None = Depends(get_optional_user),
) -> None:
    scope = f"user:{user.id}" if user else f"ip:{getattr(request.state, 'client_ip', None) or (request.client.host if request.client else 'unknown')}"
    await consume_rate_limit(
        redis,
        bucket_key=f"customiser_parse:{scope}",
        capacity=20,
        refill_per_second=0.5,
    )


@router.post(
    "/customiser/parse",
    response_model=CustomiserParseResponse,
    operation_id="customiser_parse",
    summary="Parse natural-language venue requirements into structured chips",
    responses={
        422: {"description": "Validation error"},
        429: {"description": "Rate limit exceeded"},
    },
)
async def parse_customiser_text(
    payload: CustomiserParseRequest,
    _rl: None = Depends(_customiser_rate_limit),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> CustomiserParseResponse:
    """Convert free-text event descriptions into editable requirement chips and missing prompts."""
    return await service.parse_requirements(db, redis, adapters, payload=payload)


@router.post(
    "/customiser/recommend",
    response_model=CustomiserRecommendResponse,
    operation_id="customiser_recommend",
    summary="Rank active venues with hard filters, deterministic scoring, and explanations",
    responses={
        422: {"description": "Validation error"},
    },
)
async def recommend_customiser_venues(
    payload: CustomiserRecommendRequest,
    user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> CustomiserRecommendResponse:
    """Filter available venues, score deterministically, compute exact paise pricing, and explain top matches."""
    return await service.recommend_venues(db, redis, adapters, payload=payload, user=user)


@router.post(
    "/customiser/ask",
    response_model=CustomiserAskResponse,
    operation_id="customiser_ask",
    summary="Ask the AI venue concierge anything in natural language",
    responses={
        422: {"description": "Validation error"},
        429: {"description": "Rate limit exceeded"},
    },
)
async def ask_customiser_concierge(
    payload: CustomiserAskRequest,
    _rl: None = Depends(_customiser_rate_limit),
    user: User | None = Depends(get_optional_user),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    adapters: AdapterRegistry = Depends(get_adapters),
    settings: Settings = Depends(get_settings),
) -> CustomiserAskResponse:
    """Answer natural-language venue questions with full catalog context, scoring, and redirect metadata."""
    return await service.ask_concierge(
        db,
        redis,
        adapters,
        settings,
        user_id=user.id if user else None,
        query=payload.query,
        history=payload.history,
        confirmed_intent=payload.confirmed_intent,
    )


@router.delete(
    "/me/customiser-history",
    response_model=CustomiserHistoryDeleteResponse,
    status_code=status.HTTP_200_OK,
    operation_id="me_delete_customiser_history",
    summary="Delete the signed-in user's saved customiser history",
    responses={
        401: {"description": "Unauthenticated"},
    },
)
async def delete_my_customiser_history(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> CustomiserHistoryDeleteResponse:
    """Erase all stored customiser request records belonging to the authenticated user."""
    return await service.delete_my_history(db, user=user)
