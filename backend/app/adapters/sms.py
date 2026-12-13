"""SMS provider adapter: Console (dev), Webhook/Termux HTTP gateway, or MSG91/Twilio."""

import json
import secrets
from abc import ABC, abstractmethod
from collections import deque
from collections.abc import Awaitable
from dataclasses import dataclass
from typing import Any, cast

import httpx

from app.core.config import Settings
from app.core.enums import SMSProviderType
from app.core.logging import get_logger
from app.core.redis import get_redis_client

logger = get_logger("app.adapters.sms")


@dataclass(slots=True)
class SMSResult:
    message_id: str
    provider: str
    status: str


class SMSAdapter(ABC):
    @abstractmethod
    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult: ...


class ConsoleSMSAdapter(SMSAdapter):
    """Local dev SMS adapter logging messages cleanly (no external gateway required)."""

    def __init__(self) -> None:
        self.sent_messages: deque[dict[str, str | None]] = deque(maxlen=50)

    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult:
        msg_id = f"sms_dev_{secrets.token_hex(6)}"
        self.sent_messages.append(
            {
                "message_id": msg_id,
                "phone": phone,
                "message": message,
                "dlt_template_id": dlt_template_id,
            }
        )
        logger.info(
            "dev_console_sms",
            message_id=msg_id,
            phone=phone,
            dlt_template_id=dlt_template_id,
            body=message,
        )
        return SMSResult(message_id=msg_id, provider=SMSProviderType.CONSOLE.value, status="sent")


class GatewaySMSAdapter(SMSAdapter):
    """Production SMS gateway adapter supporting MSG91 / Twilio with DLT template ID."""

    def __init__(self, provider: SMSProviderType, api_key: str, dlt_entity_id: str) -> None:
        self.provider = provider
        self.api_key = api_key
        self.dlt_entity_id = dlt_entity_id

    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult:
        async with httpx.AsyncClient(timeout=10.0) as client:
            if self.provider == SMSProviderType.MSG91:
                resp = await client.post(
                    "https://control.msg91.com/api/v5/flow/",
                    headers={"authkey": self.api_key, "Content-Type": "application/json"},
                    json={
                        "template_id": dlt_template_id or "",
                        "DLT_TE_ID": dlt_template_id or "",
                        "entity_id": self.dlt_entity_id,
                        "recipients": [{"mobiles": phone.lstrip("+"), "message": message}],
                    },
                )
                resp.raise_for_status()
                data = resp.json()
                return SMSResult(
                    message_id=str(data.get("request_id", "")),
                    provider=self.provider.value,
                    status="sent",
                )
            # Twilio fallback using account_sid:auth_token stored in api_key
            account_sid, _, auth_token = self.api_key.partition(":")
            resp = await client.post(
                f"https://api.twilio.com/2010-04-01/Accounts/{account_sid}/Messages.json",
                auth=(account_sid, auth_token),
                data={"To": phone, "From": self.dlt_entity_id, "Body": message},
            )
            resp.raise_for_status()
            data = resp.json()
            return SMSResult(
                message_id=str(data.get("sid", "")),
                provider=self.provider.value,
                status="sent",
            )


class WebhookSMSAdapter(SMSAdapter):
    """HTTP webhook SMS adapter (compatible with Android Termux gateway or custom relays)."""

    def __init__(
        self,
        webhook_url: str,
        api_key: str,
        sim_slot: int = 0,
        provider_name: str = "webhook",
    ) -> None:
        self.webhook_url = webhook_url.strip()
        self.api_key = api_key
        self.sim_slot = sim_slot
        self.provider_name = provider_name

    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult:
        if not self.webhook_url:
            raise RuntimeError("SMS_WEBHOOK_URL is not configured")

        async with httpx.AsyncClient(timeout=20.0) as client:
            resp = await client.post(
                self.webhook_url,
                headers={
                    "Content-Type": "application/json",
                    "x-api-key": self.api_key,
                },
                json={
                    "phone": phone,
                    "message": message,
                    "sim_slot": self.sim_slot,
                },
            )
            resp.raise_for_status()
            data: dict[str, object] = {}
            try:
                parsed = resp.json()
                if isinstance(parsed, dict):
                    data = parsed
            except ValueError:
                data = {}
            msg_id = str(
                data.get("message_id") or data.get("id") or f"sms_wh_{secrets.token_hex(6)}"
            )
            return SMSResult(message_id=msg_id, provider=self.provider_name, status="sent")


class WSRelaySMSAdapter(SMSAdapter):
    """Outbound WebSocket SMS relay adapter pushing urgent SMS onto Redis for live Termux WS."""

    def __init__(self, *, max_chars: int = 160, timeout_seconds: float = 12.0) -> None:
        self.max_chars = max(20, max_chars)
        self.timeout_seconds = timeout_seconds

    async def send_sms(
        self,
        phone: str,
        message: str,
        *,
        dlt_template_id: str | None = None,
    ) -> SMSResult:
        _ = dlt_template_id
        redis = get_redis_client()
        online = await redis.get("sms:ws_gateway:online")
        if not online:
            raise RuntimeError("Phone SMS WebSocket relay is offline.")
        job_id = secrets.token_hex(10)
        result_key = f"sms:otp_result:{job_id}"
        payload = json.dumps(
            {
                "log_id": "",
                "phone": phone,
                "message": message[: self.max_chars],
                "priority": True,
                "attempt": 1,
                "result_key": result_key,
            },
            separators=(",", ":"),
        )
        await cast(Awaitable[int], redis.rpush("sms:otp_queue", payload))
        await redis.publish("sms:wakeup", "1")
        popped = await cast(
            Awaitable[list[Any] | None],
            redis.blpop([result_key], timeout=int(self.timeout_seconds)),
        )
        if not popped:
            raise TimeoutError("Timed out waiting for Android phone SMS WebSocket relay.")
        raw_res = popped[1]
        parsed = json.loads(raw_res) if isinstance(raw_res, str) else {}
        if not parsed.get("ok"):
            raise RuntimeError(str(parsed.get("error") or "Phone SMS relay failed."))
        return SMSResult(
            message_id=str(parsed.get("message_id") or f"ws_{job_id}"),
            provider=SMSProviderType.WS_RELAY.value,
            status="sent",
        )


def build_sms_adapter(settings: Settings) -> SMSAdapter:
    if settings.sms_provider == SMSProviderType.CONSOLE:
        return ConsoleSMSAdapter()
    if settings.sms_provider == SMSProviderType.WS_RELAY:
        return WSRelaySMSAdapter(max_chars=settings.sms_max_chars)
    if settings.sms_provider in {SMSProviderType.WEBHOOK, SMSProviderType.TERMUX}:
        return WebhookSMSAdapter(
            settings.sms_webhook_url,
            settings.sms_provider_api_key,
            sim_slot=settings.sms_webhook_sim_slot,
            provider_name=settings.sms_provider.value,
        )
    return GatewaySMSAdapter(
        settings.sms_provider,
        settings.sms_provider_api_key,
        settings.sms_dlt_entity_id,
    )
