"""Email adapter: SMTP (Mailpit locally) vs SendGrid/SES provider."""

import secrets
from abc import ABC, abstractmethod
from dataclasses import dataclass
from email.message import EmailMessage

import aiosmtplib
import httpx

from app.core.config import Settings
from app.core.enums import EmailProviderType


@dataclass(slots=True)
class EmailResult:
    message_id: str
    provider: str
    status: str


class EmailAdapter(ABC):
    @abstractmethod
    async def send_email(
        self,
        *,
        to: str,
        subject: str,
        body_text: str,
        body_html: str | None = None,
        attachments: list[tuple[str, bytes, str]] | None = None,
    ) -> EmailResult: ...


class SMTPEmailAdapter(EmailAdapter):
    """SMTP adapter targeting Mailpit locally or any standard SMTP server."""

    def __init__(self, settings: Settings) -> None:
        self.host = settings.smtp_host
        self.port = settings.smtp_port
        self.username = settings.smtp_user or None
        self.password = settings.smtp_password or None
        self.use_tls = settings.smtp_use_tls
        self.from_email = settings.smtp_from_email
        self.from_name = settings.smtp_from_name

    async def send_email(
        self,
        *,
        to: str,
        subject: str,
        body_text: str,
        body_html: str | None = None,
        attachments: list[tuple[str, bytes, str]] | None = None,
    ) -> EmailResult:
        msg = EmailMessage()
        msg["From"] = f"{self.from_name} <{self.from_email}>"
        msg["To"] = to
        msg["Subject"] = subject
        message_id = f"<{secrets.token_hex(12)}@sjb-venue-hub.local>"
        msg["Message-ID"] = message_id

        msg.set_content(body_text)
        if body_html:
            msg.add_alternative(body_html, subtype="html")

        for filename, content, mime_type in attachments or []:
            maintype, _, subtype = mime_type.partition("/")
            msg.add_attachment(
                content,
                maintype=maintype or "application",
                subtype=subtype or "octet-stream",
                filename=filename,
            )

        await aiosmtplib.send(
            msg,
            hostname=self.host,
            port=self.port,
            username=self.username,
            password=self.password,
            start_tls=self.use_tls,
        )
        return EmailResult(message_id=message_id, provider=EmailProviderType.SMTP.value, status="sent")


class SendGridEmailAdapter(EmailAdapter):
    """HTTP email adapter for SendGrid / API providers."""

    def __init__(self, settings: Settings) -> None:
        self.api_key = settings.email_provider_api_key
        self.from_email = settings.smtp_from_email
        self.from_name = settings.smtp_from_name
        self.provider = settings.email_provider.value

    async def send_email(
        self,
        *,
        to: str,
        subject: str,
        body_text: str,
        body_html: str | None = None,
        attachments: list[tuple[str, bytes, str]] | None = None,
    ) -> EmailResult:
        content = [{"type": "text/plain", "value": body_text}]
        if body_html:
            content.append({"type": "text/html", "value": body_html})
        payload = {
            "personalizations": [{"to": [{"email": to}]}],
            "from": {"email": self.from_email, "name": self.from_name},
            "subject": subject,
            "content": content,
        }
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(
                "https://api.sendgrid.com/v3/mail/send",
                headers={"Authorization": f"Bearer {self.api_key}"},
                json=payload,
            )
            resp.raise_for_status()
            msg_id = resp.headers.get("X-Message-Id", f"sg_{secrets.token_hex(8)}")
        return EmailResult(message_id=msg_id, provider=self.provider, status="sent")


def build_email_adapter(settings: Settings) -> EmailAdapter:
    if settings.email_provider == EmailProviderType.SMTP:
        return SMTPEmailAdapter(settings)
    return SendGridEmailAdapter(settings)
