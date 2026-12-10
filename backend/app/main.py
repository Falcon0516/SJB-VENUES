"""FastAPI application factory and lifespan configuration."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

import sentry_sdk
from fastapi import FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import ORJSONResponse
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.responses import Response
from starlette.types import ASGIApp

from app.core.config import Settings, get_settings
from app.core.database import get_engine
from app.core.enums import ErrorCode
from app.core.errors import error_payload, register_exception_handlers
from app.core.health import router as health_router
from app.core.logging import RequestContextMiddleware, configure_logging
from app.core.redis import close_redis
from app.modules.audit.router import router as audit_router
from app.modules.auth.router import admin_auth_router, staff_auth_router
from app.modules.auth.router import router as auth_router
from app.modules.rbac.router import admin_router as rbac_admin_router
from app.modules.rbac.router import staff_router as rbac_staff_router
from app.modules.settings.router import admin_router as settings_admin_router
from app.modules.settings.router import public_router as settings_public_router


class MaxRequestSizeMiddleware(BaseHTTPMiddleware):
    """Reject requests whose Content-Length exceeds configured MAX_REQUEST_BYTES."""

    def __init__(self, app: ASGIApp, max_bytes: int) -> None:
        super().__init__(app)
        self.max_bytes = max_bytes

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        content_length = request.headers.get("Content-Length")
        if content_length is not None:
            try:
                if int(content_length) > self.max_bytes:
                    return ORJSONResponse(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        content=error_payload(
                            ErrorCode.UPLOAD_INVALID,
                            "Request body exceeds maximum allowed size.",
                            {"max_bytes": self.max_bytes},
                        ),
                    )
            except ValueError:
                pass
        return await call_next(request)


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    yield
    await close_redis()
    await get_engine().dispose()


def create_app(settings_override: Settings | None = None) -> FastAPI:
    settings = settings_override or get_settings()
    configure_logging(settings.log_level)

    if settings.sentry_dsn:
        sentry_sdk.init(dsn=settings.sentry_dsn, environment=settings.app_env.value)

    app = FastAPI(
        title=settings.app_name,
        version="0.1.0",
        default_response_class=ORJSONResponse,
        lifespan=lifespan,
    )

    register_exception_handlers(app)

    app.add_middleware(MaxRequestSizeMiddleware, max_bytes=settings.max_request_bytes)
    app.add_middleware(RequestContextMiddleware)
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.allowed_origins,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=[
            "Authorization",
            "Content-Type",
            "Idempotency-Key",
            "X-Request-ID",
        ],
    )

    # Infrastructure health routes
    app.include_router(health_router)

    # Versioned API routers (/api/v1)
    prefix = settings.api_prefix
    app.include_router(auth_router, prefix=prefix)
    app.include_router(staff_auth_router, prefix=prefix)
    app.include_router(admin_auth_router, prefix=prefix)
    app.include_router(rbac_staff_router, prefix=prefix)
    app.include_router(rbac_admin_router, prefix=prefix)
    app.include_router(audit_router, prefix=prefix)
    app.include_router(settings_public_router, prefix=prefix)
    app.include_router(settings_admin_router, prefix=prefix)

    return app


app = create_app()
