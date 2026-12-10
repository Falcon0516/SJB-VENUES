"""Health, readiness, and lightweight Prometheus metrics endpoints."""

from fastapi import APIRouter, Depends, Response, status

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import check_database_health
from app.core.enums import ErrorCode
from app.core.errors import AppError
from app.core.redis import check_redis_health

router = APIRouter(tags=["Health"])


@router.get("/healthz")
async def healthz(settings: Settings = Depends(get_settings)) -> dict[str, str]:
    """Liveness probe."""
    return {"status": "ok", "env": settings.app_env.value}


@router.get("/readyz")
async def readyz(adapters: AdapterRegistry = Depends(get_adapters)) -> dict[str, object]:
    """Readiness probe checking PostgreSQL, Redis, and object storage."""
    db_ok = await check_database_health()
    redis_ok = await check_redis_health()
    storage_ok = await adapters.storage.ping()

    checks = {
        "database": "ok" if db_ok else "unavailable",
        "redis": "ok" if redis_ok else "unavailable",
        "storage": "ok" if storage_ok else "unavailable",
    }
    if not (db_ok and redis_ok and storage_ok):
        raise AppError(
            ErrorCode.SERVICE_UNAVAILABLE,
            "One or more backing dependencies are unavailable.",
            details={"checks": checks},
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        )
    return {"status": "ready", "checks": checks}


@router.get("/metrics", include_in_schema=False)
async def metrics() -> Response:
    """Minimal Prometheus metrics exposition."""
    db_ok = 1 if await check_database_health() else 0
    redis_ok = 1 if await check_redis_health() else 0
    body = (
        "# HELP sjb_api_up Whether the API process is up.\n"
        "# TYPE sjb_api_up gauge\n"
        "sjb_api_up 1\n"
        "# HELP sjb_dependency_up Dependency reachability (1=up, 0=down).\n"
        "# TYPE sjb_dependency_up gauge\n"
        f'sjb_dependency_up{{component="database"}} {db_ok}\n'
        f'sjb_dependency_up{{component="redis"}} {redis_ok}\n'
    )
    return Response(content=body, media_type="text/plain; version=0.0.4")
