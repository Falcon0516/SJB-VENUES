"""Internal domain event bus and Redis pub/sub broadcaster for realtime updates."""

import json
import uuid
from collections import defaultdict
from collections.abc import AsyncGenerator, Awaitable, Callable
from dataclasses import dataclass, field
from datetime import datetime
from typing import Any

from app.core.logging import get_logger
from app.core.redis import get_redis_client
from app.core.time import utc_now

logger = get_logger(__name__)

STAFF_EVENTS_CHANNEL = "sjb:staff_events"

EventHandler = Callable[["DomainEvent"], Awaitable[None]]


@dataclass(slots=True)
class DomainEvent:
    name: str
    payload: dict[str, Any]
    actor_id: uuid.UUID | None = None
    occurred_at: datetime = field(default_factory=utc_now)
    publish_realtime: bool = False


class EventBus:
    """In-process async domain event dispatcher with optional Redis pub/sub broadcast."""

    def __init__(self) -> None:
        self._handlers: dict[str, list[EventHandler]] = defaultdict(list)

    def subscribe(self, event_name: str, handler: EventHandler) -> None:
        self._handlers[event_name].append(handler)

    def clear(self) -> None:
        self._handlers.clear()

    async def publish(self, event: DomainEvent) -> None:
        handlers = [*self._handlers.get(event.name, ()), *self._handlers.get("*", ())]
        for handler in handlers:
            try:
                await handler(event)
            except Exception:
                logger.exception(
                    "domain_event_handler_failed",
                    event_name=event.name,
                    handler=getattr(handler, "__name__", repr(handler)),
                )

        if event.publish_realtime:
            try:
                redis = get_redis_client()
                envelope = json.dumps(
                    {
                        "event": event.name,
                        "payload": event.payload,
                        "actor_id": str(event.actor_id) if event.actor_id else None,
                        "occurred_at": event.occurred_at.isoformat(),
                    },
                    default=str,
                )
                await redis.publish(STAFF_EVENTS_CHANNEL, envelope)
            except Exception:
                logger.warning("redis_realtime_publish_failed", event_name=event.name)


event_bus = EventBus()


async def subscribe_staff_events() -> AsyncGenerator[str, None]:
    """Subscribe to Redis pub/sub channel for SSE staff stream consumers."""
    redis = get_redis_client()
    pubsub = redis.pubsub()
    await pubsub.subscribe(STAFF_EVENTS_CHANNEL)
    try:
        async for message in pubsub.listen():
            if message.get("type") == "message":
                data = message.get("data")
                if isinstance(data, str):
                    yield data
    finally:
        await pubsub.unsubscribe(STAFF_EVENTS_CHANNEL)
        await pubsub.aclose()  # type: ignore[no-untyped-call]
