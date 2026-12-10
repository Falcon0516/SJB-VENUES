"""Opaque cursor pagination primitives."""

import base64
import binascii
import json
from typing import Any

from fastapi import Query, status
from pydantic import BaseModel

from app.core.enums import ErrorCode
from app.core.errors import AppError


class CursorPage[T](BaseModel):
    items: list[T]
    next_cursor: str | None = None


class PaginationParams:
    def __init__(
        self,
        cursor: str | None = Query(default=None, description="Opaque pagination cursor"),
        limit: int = Query(default=20, ge=1, le=100, description="Page size (1..100)"),
    ) -> None:
        self.cursor = cursor
        self.limit = limit


def encode_cursor(payload: dict[str, Any]) -> str:
    raw = json.dumps(payload, separators=(",", ":"), sort_keys=True, default=str).encode("utf-8")
    return base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")


def decode_cursor(cursor: str | None) -> dict[str, Any] | None:
    if not cursor:
        return None
    try:
        padded = cursor + "=" * (-len(cursor) % 4)
        decoded = base64.urlsafe_b64decode(padded.encode("ascii"))
        data = json.loads(decoded.decode("utf-8"))
        if not isinstance(data, dict):
            raise ValueError("Cursor payload must be an object.")
        return data
    except (binascii.Error, UnicodeDecodeError, json.JSONDecodeError, ValueError) as exc:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "Invalid pagination cursor.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        ) from exc
