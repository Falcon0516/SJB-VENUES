"""FastAPI application factory and lifespan configuration."""

import re
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from urllib.parse import urlparse

import sentry_sdk
from fastapi import APIRouter, FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import ORJSONResponse
from fastapi.routing import APIRoute
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.responses import Response
from starlette.types import ASGIApp

from app.core.config import Settings, get_settings
from app.core.database import get_engine
from app.core.enums import AppEnv, ErrorCode
from app.core.errors import error_payload, register_exception_handlers
from app.core.health import router as health_router
from app.core.logging import RequestContextMiddleware, configure_logging
from app.core.redis import close_redis
from app.modules.approvals.router import (
    admin_escalation_router as approvals_escalation_router,
)
from app.modules.approvals.router import (
    admin_policies_router as approvals_policies_router,
)
from app.modules.approvals.router import staff_router as approvals_staff_router
from app.modules.audit.router import router as audit_router
from app.modules.auth.router import admin_auth_router, staff_auth_router
from app.modules.auth.router import me_router as auth_me_router
from app.modules.auth.router import router as auth_router
from app.modules.availability.router import admin_router as availability_admin_router
from app.modules.availability.router import holds_router as availability_holds_router
from app.modules.availability.router import public_router as availability_public_router
from app.modules.availability.router import staff_router as availability_staff_router
from app.modules.bookings.router import pass_router as booking_pass_router
from app.modules.bookings.router import router as bookings_router
from app.modules.bookings.router import staff_router as bookings_staff_router
from app.modules.catalog.router import admin_router as catalog_admin_router
from app.modules.catalog.router import public_router as catalog_public_router
from app.modules.cms.router import admin_router as cms_admin_router
from app.modules.cms.router import public_router as cms_public_router
from app.modules.contact.router import admin_router as contact_admin_router
from app.modules.contact.router import public_router as contact_public_router
from app.modules.customiser.router import router as customiser_router
from app.modules.documents.router import me_router as documents_me_router
from app.modules.documents.router import staff_router as documents_staff_router
from app.modules.forms.router import admin_router as forms_admin_router
from app.modules.forms.router import public_router as forms_public_router
from app.modules.invoices.router import admin_router as invoices_admin_router
from app.modules.invoices.router import booking_router as invoices_booking_router
from app.modules.invoices.router import public_router as invoices_public_router
from app.modules.invoices.router import staff_router as invoices_staff_router
from app.modules.media.router import admin_router as media_admin_router
from app.modules.media.router import public_router as media_public_router
from app.modules.notifications.router import admin_router as notifications_admin_router
from app.modules.notifications.router import me_router as notifications_me_router
from app.modules.notifications.router import (
    public_assets_router as notifications_assets_router,
)
from app.modules.notifications.router import (
    sms_gateway_router as notifications_sms_gateway_router,
)
from app.modules.notifications.router import staff_router as notifications_staff_router
from app.modules.payments.router import dev_router as payments_dev_router
from app.modules.payments.router import me_router as payments_me_router
from app.modules.payments.router import router as payments_router
from app.modules.payments.router import (
    staff_deposits_router,
    staff_payments_router,
)
from app.modules.payments.router import webhooks_router as payments_webhooks_router
from app.modules.pricing.router import admin_router as pricing_admin_router
from app.modules.pricing.router import public_router as pricing_public_router
from app.modules.rbac.router import admin_router as rbac_admin_router
from app.modules.rbac.router import staff_router as rbac_staff_router
from app.modules.realtime.router import router as realtime_router
from app.modules.reports.router import router as reports_router
from app.modules.settings.router import admin_router as settings_admin_router
from app.modules.settings.router import public_router as settings_public_router
from app.modules.staff_ai.router import router as staff_ai_router
from app.modules.venues.router import admin_router as venues_admin_router
from app.modules.venues.router import public_router as venues_public_router


class MaxRequestSizeMiddleware(BaseHTTPMiddleware):
    """Reject requests whose Content-Length exceeds configured MAX_REQUEST_BYTES."""

    def __init__(self, app: ASGIApp, max_bytes: int) -> None:
        super().__init__(app)
        self.max_bytes = max_bytes

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        effective_max = (
            max(self.max_bytes, 110 * 1024 * 1024)
            if request.url.path.endswith("/admin/media/upload")
            else self.max_bytes
        )
        content_length = request.headers.get("Content-Length")
        if content_length is not None:
            try:
                if int(content_length) > effective_max:
                    return ORJSONResponse(
                        status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                        content=error_payload(
                            ErrorCode.UPLOAD_INVALID,
                            "Request body exceeds maximum allowed size.",
                            {"max_bytes": effective_max},
                        ),
                    )
            except ValueError:
                pass
        return await call_next(request)


_SAFE_HOST_RE = re.compile(r"^[A-Za-z0-9.\-:\[\]]+$")


class HostAwareUrlRewriteMiddleware(BaseHTTPMiddleware):
    """Normalize public-media and API URLs in JSON responses to the caller's request Host."""

    def __init__(self, app: ASGIApp, settings: Settings) -> None:
        super().__init__(app)
        self.api_prefix = settings.api_prefix.rstrip("/")
        bucket = re.escape(settings.s3_bucket.strip("/"))

        storage_hosts = {
            "localhost:9000",
            "127.0.0.1:9000",
            "10.0.2.2:9000",
            "minio:9000",
            "100.91.58.36:9000",
            "localhost",
            "127.0.0.1",
            "10.0.2.2",
            "minio",
            "100.91.58.36",
        }
        cdn_netloc = urlparse(settings.cdn_base_url).netloc.strip()
        if cdn_netloc:
            storage_hosts.add(cdn_netloc)
        s3_pub_netloc = urlparse(settings.s3_public_endpoint).netloc.strip()
        if s3_pub_netloc:
            storage_hosts.add(s3_pub_netloc)

        api_hosts = {
            "localhost:8000",
            "127.0.0.1:8000",
            "10.0.2.2:8000",
            "100.91.58.36:8000",
            "localhost",
            "127.0.0.1",
            "10.0.2.2",
            "100.91.58.36",
        }
        pub_netloc = urlparse(settings.public_base_url).netloc.strip()
        if pub_netloc:
            api_hosts.add(pub_netloc)

        storage_alt = "|".join(
            re.escape(h) for h in sorted(storage_hosts, key=len, reverse=True)
        )
        api_alt = "|".join(re.escape(h) for h in sorted(api_hosts, key=len, reverse=True))

        # Only match non-presigned public-media URLs (terminating at JSON quote/whitespace, no ?X-Amz-...)
        self._public_media_re = re.compile(
            rf'https?://(?:{storage_alt})/{bucket}/([^"\\\s?]+)(?=["\\\s])'
        )
        self._api_url_re = re.compile(
            rf'https?://(?:{api_alt})({re.escape(self.api_prefix)}/[^"\\\s]*)'
        )

    def rewrite_json_text(self, text: str, request_origin: str) -> str:
        rewritten = self._public_media_re.sub(
            rf"{request_origin}{self.api_prefix}/public-media/\1", text
        )
        return self._api_url_re.sub(rf"{request_origin}\1", rewritten)

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        response = await call_next(request)
        if not request.url.path.startswith(self.api_prefix):
            return response
        content_type = response.headers.get("content-type", "")
        if not content_type.lower().startswith("application/json"):
            return response
        host_header = (
            (request.headers.get("x-forwarded-host") or request.headers.get("host") or "")
            .split(",")[0]
            .strip()
        )
        if not host_header or not _SAFE_HOST_RE.fullmatch(host_header):
            return response
        scheme = (
            (request.headers.get("x-forwarded-proto") or request.url.scheme or "http")
            .split(",")[0]
            .strip()
            .lower()
        )
        if scheme not in {"http", "https"}:
            scheme = "http"

        body_iter = getattr(response, "body_iterator", None)
        if body_iter is None:
            return response

        chunks: list[bytes] = []
        async for chunk in body_iter:
            chunks.append(chunk.encode("utf-8") if isinstance(chunk, str) else bytes(chunk))
        raw_body = b"".join(chunks)

        if b"http" in raw_body:
            origin = f"{scheme}://{host_header}"
            rewritten = self.rewrite_json_text(raw_body.decode("utf-8"), origin).encode("utf-8")
        else:
            rewritten = raw_body

        resolved_media_type = (
            response.media_type
            or content_type.split(";", 1)[0].strip()
            or "application/json"
        )
        new_response = Response(
            content=rewritten,
            status_code=response.status_code,
            media_type=resolved_media_type,
        )
        for k, v in response.headers.items():
            if k.lower() not in {"content-length", "content-type"}:
                new_response.headers.append(k, v)
        if "cache-control" not in new_response.headers:
            new_response.headers["Cache-Control"] = "no-store, no-cache, must-revalidate"
        return new_response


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
    app.add_middleware(HostAwareUrlRewriteMiddleware, settings=settings)
    app.add_middleware(RequestContextMiddleware)
    allow_origin_regex = (
        r"^https?://(localhost|127\.0\.0\.1|10\.0\.2\.2|100\.\d{1,3}\.\d{1,3}\.\d{1,3})(:\d+)?$"
        if settings.app_env != AppEnv.PRODUCTION
        else None
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.allowed_origins,
        allow_origin_regex=allow_origin_regex,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=[
            "Accept",
            "Authorization",
            "Content-Type",
            "Idempotency-Key",
            "X-Request-ID",
        ],
        expose_headers=["Content-Disposition", "X-Request-ID"],
    )

    # Infrastructure health routes
    app.include_router(health_router)

    # Versioned API routers (/api/v1) with explicit route precedence
    prefix = settings.api_prefix
    # A01 foundation
    app.include_router(auth_router, prefix=prefix)
    app.include_router(auth_me_router, prefix=prefix)
    app.include_router(staff_auth_router, prefix=prefix)
    app.include_router(admin_auth_router, prefix=prefix)
    app.include_router(rbac_staff_router, prefix=prefix)
    app.include_router(rbac_admin_router, prefix=prefix)
    app.include_router(audit_router, prefix=prefix)
    app.include_router(settings_public_router, prefix=prefix)
    app.include_router(settings_admin_router, prefix=prefix)

    # A03 availability (public availability & holds mounted before A02 venues & A03 bookings)
    app.include_router(availability_public_router, prefix=prefix)
    app.include_router(availability_holds_router, prefix=prefix)
    app.include_router(availability_staff_router, prefix=prefix)
    app.include_router(availability_admin_router, prefix=prefix)

    # A02 venues (omit superseded GET /venues/{venue_id}/availability handled by availability router)
    app.include_router(
        _router_without_routes(
            venues_public_router,
            excluded={("GET", "/venues/{venue_id}/availability")},
        ),
        prefix=prefix,
    )
    app.include_router(venues_admin_router, prefix=prefix)
    app.include_router(catalog_public_router, prefix=prefix)
    app.include_router(catalog_admin_router, prefix=prefix)
    app.include_router(pricing_public_router, prefix=prefix)
    app.include_router(pricing_admin_router, prefix=prefix)
    app.include_router(media_public_router, prefix=prefix)
    app.include_router(media_admin_router, prefix=prefix)
    app.include_router(documents_me_router, prefix=prefix)
    app.include_router(documents_staff_router, prefix=prefix)
    app.include_router(cms_public_router, prefix=prefix)
    app.include_router(cms_admin_router, prefix=prefix)
    app.include_router(forms_public_router, prefix=prefix)
    app.include_router(forms_admin_router, prefix=prefix)
    app.include_router(contact_public_router, prefix=prefix)
    app.include_router(contact_admin_router, prefix=prefix)

    # A03 bookings & approvals (bookings staff router before approvals staff router)
    app.include_router(bookings_router, prefix=prefix)
    app.include_router(booking_pass_router, prefix=prefix)
    app.include_router(bookings_staff_router, prefix=prefix)
    app.include_router(approvals_escalation_router, prefix=prefix)
    app.include_router(approvals_policies_router, prefix=prefix)
    app.include_router(approvals_staff_router, prefix=prefix)

    # A04 payments, invoices, notifications
    app.include_router(payments_router, prefix=prefix)
    app.include_router(payments_me_router, prefix=prefix)
    app.include_router(staff_payments_router, prefix=prefix)
    app.include_router(staff_deposits_router, prefix=prefix)
    app.include_router(payments_webhooks_router, prefix=prefix)
    app.include_router(payments_dev_router, prefix=prefix)
    app.include_router(invoices_booking_router, prefix=prefix)
    app.include_router(invoices_staff_router, prefix=prefix)
    app.include_router(invoices_public_router, prefix=prefix)
    app.include_router(invoices_admin_router, prefix=prefix)
    app.include_router(notifications_me_router, prefix=prefix)
    app.include_router(notifications_staff_router, prefix=prefix)
    app.include_router(notifications_admin_router, prefix=prefix)
    app.include_router(notifications_assets_router, prefix=prefix)
    app.include_router(notifications_sms_gateway_router, prefix=prefix)

    # A05 customiser, staff_ai, reports, realtime
    app.include_router(customiser_router, prefix=prefix)
    app.include_router(staff_ai_router, prefix=prefix)
    app.include_router(reports_router, prefix=prefix)
    app.include_router(realtime_router, prefix=prefix)

    return app


def _router_without_routes(
    source: APIRouter,
    *,
    excluded: set[tuple[str, str]],
) -> APIRouter:
    """Return a shallow clone of source excluding superseded (method, path) routes."""
    filtered = APIRouter(
        prefix=source.prefix,
        tags=list(source.tags),
        dependencies=list(source.dependencies),
    )
    for route in source.routes:
        if isinstance(route, APIRoute):
            methods = {m.upper() for m in (route.methods or set())}
            if any((method, route.path) in excluded for method in methods):
                continue
        filtered.routes.append(route)
    return filtered


app = create_app()
