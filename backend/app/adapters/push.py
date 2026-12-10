"""Push notification adapter: Log (local) vs FCM (production)."""

import asyncio
import secrets
from abc import ABC, abstractmethod
from dataclasses import dataclass

from app.core.config import Settings
from app.core.logging import get_logger

logger = get_logger("app.adapters.push")


@dataclass(slots=True)
class PushResult:
    message_id: str
    provider: str
    status: str


class PushAdapter(ABC):
    @abstractmethod
    async def send_push(
        self,
        *,
        token: str,
        title: str,
        body: str,
        data: dict[str, str] | None = None,
    ) -> PushResult: ...


class LogPushAdapter(PushAdapter):
    """Local push adapter logging notification payloads cleanly."""

    async def send_push(
        self,
        *,
        token: str,
        title: str,
        body: str,
        data: dict[str, str] | None = None,
    ) -> PushResult:
        msg_id = f"push_log_{secrets.token_hex(6)}"
        logger.info("dev_push_notification", message_id=msg_id, title=title, body=body, data=data)
        return PushResult(message_id=msg_id, provider="log", status="sent")


class FCMPushAdapter(PushAdapter):
    """Firebase Cloud Messaging push adapter."""

    async def send_push(
        self,
        *,
        token: str,
        title: str,
        body: str,
        data: dict[str, str] | None = None,
    ) -> PushResult:
        from firebase_admin import messaging

        message = messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            data=data or {},
            token=token,
        )
        msg_id = await asyncio.to_thread(messaging.send, message)
        return PushResult(message_id=str(msg_id), provider="fcm", status="sent")


def build_push_adapter(settings: Settings) -> PushAdapter:
    if settings.push_provider == "fcm":
        return FCMPushAdapter()
    return LogPushAdapter()
