"""Structured JSON logging with PII/secret redaction and request ID middleware."""

import logging
import sys
import time
from collections.abc import MutableMapping
from typing import Any

import structlog
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.requests import Request
from starlette.responses import Response
from uuid_utils import uuid7

REDACTED_VALUE = "[REDACTED]"
SENSITIVE_KEYS: frozenset[str] = frozenset(
    {
        "password",
        "password_hash",
        "new_password",
        "current_password",
        "secret",
        "secret_key",
        "encryption_key",
        "token",
        "access_token",
        "refresh_token",
        "id_token",
        "temp_token",
        "authorization",
        "cookie",
        "set-cookie",
        "x-api-key",
        "otp",
        "otp_code",
        "totp_code",
        "totp_secret",
        "recovery_code",
        "recovery_codes",
        "card_number",
        "cvv",
        "razorpay_signature",
        "firebase_credentials_json",
    }
)


def redact_sensitive(obj: Any) -> Any:
    """Recursively mask sensitive keys in dict/list structures."""
    if isinstance(obj, dict):
        cleaned: dict[str, Any] = {}
        for k, v in obj.items():
            key_str = str(k).lower()
            if key_str in SENSITIVE_KEYS or any(
                suffix in key_str for suffix in ("_secret", "_password", "_token", "_hash")
            ):
                cleaned[str(k)] = REDACTED_VALUE
            else:
                cleaned[str(k)] = redact_sensitive(v)
        return cleaned
    if isinstance(obj, list):
        return [redact_sensitive(item) for item in obj]
    return obj


def _redaction_processor(
    _logger: Any, _method_name: str, event_dict: MutableMapping[str, Any]
) -> MutableMapping[str, Any]:
    redacted = redact_sensitive(dict(event_dict))
    assert isinstance(redacted, dict)
    return redacted


def configure_logging(log_level: str = "INFO") -> None:
    """Configure structlog JSON output and standard library logging bridge."""
    level = getattr(logging, log_level.upper(), logging.INFO)

    shared_processors: list[structlog.types.Processor] = [
        structlog.contextvars.merge_contextvars,
        structlog.stdlib.add_log_level,
        structlog.stdlib.add_logger_name,
        structlog.processors.TimeStamper(fmt="iso", utc=True),
        _redaction_processor,
        structlog.processors.StackInfoRenderer(),
        structlog.processors.format_exc_info,
    ]

    structlog.configure(
        processors=[
            *shared_processors,
            structlog.processors.JSONRenderer(),
        ],
        wrapper_class=structlog.stdlib.BoundLogger,
        logger_factory=structlog.stdlib.LoggerFactory(),
        cache_logger_on_first_use=True,
    )

    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(logging.Formatter("%(message)s"))

    root_logger = logging.getLogger()
    root_logger.handlers.clear()
    root_logger.addHandler(handler)
    root_logger.setLevel(level)

    for noisy in ("uvicorn.access", "httpx", "botocore"):
        logging.getLogger(noisy).setLevel(logging.WARNING)


def get_logger(name: str) -> structlog.stdlib.BoundLogger:
    return structlog.stdlib.get_logger(name)


class RequestContextMiddleware(BaseHTTPMiddleware):
    """Bind request_id, emit structured request logs, and attach security headers."""

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        request_id = request.headers.get("X-Request-ID") or str(uuid7())
        request.state.request_id = request_id
        client_ip = (
            request.headers.get("X-Forwarded-For", "").split(",")[0].strip()
            or (request.client.host if request.client else "unknown")
        )
        request.state.client_ip = client_ip

        structlog.contextvars.clear_contextvars()
        structlog.contextvars.bind_contextvars(
            request_id=request_id,
            method=request.method,
            path=request.url.path,
            client_ip=client_ip,
        )

        logger = get_logger("app.http")
        start = time.perf_counter()
        response = await call_next(request)
        duration_ms = round((time.perf_counter() - start) * 1000, 2)

        response.headers["X-Request-ID"] = request_id
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "strict-origin-when-cross-origin")

        logger.info(
            "http_request",
            status_code=response.status_code,
            duration_ms=duration_ms,
        )
        structlog.contextvars.clear_contextvars()
        return response
