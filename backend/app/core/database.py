"""Async SQLAlchemy 2.x database engine, session dependency, and model mixins."""

import asyncio
import uuid
from collections.abc import AsyncGenerator
from datetime import UTC, datetime

from sqlalchemy import DateTime, text
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column
from uuid_utils import uuid7

from app.core.config import get_settings


def new_uuid7() -> uuid.UUID:
    """Generate a time-ordered UUID v7 as a standard Python uuid.UUID."""
    return uuid.UUID(bytes=uuid7().bytes)


def utc_now_dt() -> datetime:
    return datetime.now(UTC)


class Base(DeclarativeBase):
    """Declarative base for all SQLAlchemy models."""


class UUIDPrimaryKeyMixin:
    id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True),
        primary_key=True,
        default=new_uuid7,
    )


class TimestampMixin:
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now_dt,
        server_default=text("now()"),
        nullable=False,
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=utc_now_dt,
        onupdate=utc_now_dt,
        server_default=text("now()"),
        nullable=False,
    )


class SoftDeleteMixin:
    archived_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
        default=None,
    )


_loop_engines: dict[int, tuple[asyncio.AbstractEventLoop, AsyncEngine]] = {}
_sync_engine: AsyncEngine | None = None


def _prune_closed_engines() -> None:
    stale = [key for key, (loop, _eng) in _loop_engines.items() if loop.is_closed()]
    for key in stale:
        _loop, eng = _loop_engines.pop(key)
        eng.sync_engine.dispose()


def clear_engine_cache() -> None:
    """Dispose and clear cached SQLAlchemy engines."""
    global _sync_engine
    for _loop, eng in list(_loop_engines.values()):
        eng.sync_engine.dispose()
    _loop_engines.clear()
    if _sync_engine is not None:
        _sync_engine.sync_engine.dispose()
        _sync_engine = None


def _build_engine() -> AsyncEngine:
    settings = get_settings()
    return create_async_engine(
        settings.database_url,
        pool_pre_ping=True,
        pool_size=10,
        max_overflow=20,
    )


def get_engine() -> AsyncEngine:
    """Return shared AsyncEngine scoped safely to the active running event loop."""
    global _sync_engine
    try:
        loop = asyncio.get_running_loop()
    except RuntimeError:
        if _sync_engine is None:
            _sync_engine = _build_engine()
        return _sync_engine

    _prune_closed_engines()
    key = id(loop)
    cached = _loop_engines.get(key)
    if cached is not None and cached[0] is loop:
        return cached[1]
    eng = _build_engine()
    _loop_engines[key] = (loop, eng)
    return eng


get_engine.cache_clear = clear_engine_cache  # type: ignore[attr-defined]


def get_session_factory() -> async_sessionmaker[AsyncSession]:
    return async_sessionmaker(
        bind=get_engine(),
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """Yield an async database session."""
    factory = get_session_factory()
    async with factory() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise


async def check_database_health() -> bool:
    """Execute a lightweight DB query for readiness checks."""
    try:
        engine = get_engine()
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
        return True
    except Exception:
        return False
