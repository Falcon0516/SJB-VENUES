"""SMS provider adapter: Console (dev) vs MSG91/Twilio gateway with DLT template ID."""

import secrets
from abc import ABC, abstractmethod
from collections import deque
from dataclasses import dataclass

import httpx

from app.core.config import Settings
from app.core.enums import SMSProviderType
from app.core.logging import get_logger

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


def build_sms_adapter(settings: Settings) -> SMSAdapter:
    if settings.sms_provider == SMSProviderType.CONSOLE:
        return ConsoleSMSAdapter()
    return GatewaySMSAdapter(
        settings.sms_provider,
        settings.sms_provider_api_key,
        settings.sms_dlt_entity_id,
    )
