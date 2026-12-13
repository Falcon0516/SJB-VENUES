"""Hardened Android Termux FastAPI SMS gateway relay for SJB Venue Hub.

Run on the Android device inside Termux bound to the device's Tailscale IP:
    export TERMUX_SMS_API_KEY="your-strong-random-key"
    uvicorn termux_sms_gateway:app --host <tailscale_ip> --port 8080 --workers 1
"""

from __future__ import annotations

import hmac
import logging
import os
import re
import shutil
import subprocess
import threading
import uuid

from fastapi import Depends, FastAPI, Header, HTTPException, status
from pydantic import BaseModel, Field, field_validator

logger = logging.getLogger("termux_sms_gateway")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

_PHONE_SEPARATOR_RE = re.compile(r"[\s\-().]+")
_E164_OR_LOCAL_RE = re.compile(r"^\+?[1-9][0-9]{6,14}$")
_sms_lock = threading.Lock()

app = FastAPI(title="Termux SMS Gateway", version="1.0.0", docs_url=None, redoc_url=None)


def sanitize_phone(raw_phone: str) -> str:
    """Normalize and strictly validate a destination phone number."""
    cleaned = _PHONE_SEPARATOR_RE.sub("", raw_phone.strip())
    if not _E164_OR_LOCAL_RE.match(cleaned):
        raise ValueError("Invalid phone number format; expected 7-15 digits with optional leading +.")
    return cleaned


class SendSMSRequest(BaseModel):
    phone: str = Field(min_length=7, max_length=32)
    message: str = Field(min_length=1, max_length=1600)
    sim_slot: int = Field(default=0, ge=0, le=1)

    @field_validator("phone")
    @classmethod
    def validate_phone(cls, value: str) -> str:
        return sanitize_phone(value)

    @field_validator("message")
    @classmethod
    def validate_message(cls, value: str) -> str:
        stripped = value.strip()
        if not stripped:
            raise ValueError("SMS message body cannot be empty.")
        return stripped


class SendSMSResponse(BaseModel):
    status: str
    message_id: str
    phone: str
    sim_slot: int


def verify_api_key(x_api_key: str | None = Header(default=None, alias="x-api-key")) -> None:
    expected = os.environ.get("TERMUX_SMS_API_KEY", "").strip()
    if not expected:
        logger.error("TERMUX_SMS_API_KEY is not configured; refusing request.")
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Gateway API key is not configured.",
        )
    if not x_api_key or not hmac.compare_digest(x_api_key.encode("utf-8"), expected.encode("utf-8")):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or missing API key.",
        )


@app.get("/healthz")
def healthz() -> dict[str, object]:
    return {
        "status": "ok",
        "termux_sms_send_available": shutil.which("termux-sms-send") is not None,
    }


@app.post("/send-sms", response_model=SendSMSResponse, dependencies=[Depends(verify_api_key)])
def send_sms(payload: SendSMSRequest) -> SendSMSResponse:
    cmd = [
        "termux-sms-send",
        "-n",
        payload.phone,
        "-s",
        str(payload.sim_slot),
    ]
    message_id = f"termux_{uuid.uuid4().hex[:12]}"

    with _sms_lock:
        try:
            subprocess.run(
                cmd,
                input=payload.message,
                capture_output=True,
                text=True,
                check=True,
                timeout=15,
            )
        except FileNotFoundError as exc:
            logger.error("termux-sms-send binary not found")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="termux-sms-send is not installed on this device.",
            ) from exc
        except subprocess.TimeoutExpired as exc:
            logger.error("termux-sms-send timed out for message_id=%s", message_id)
            raise HTTPException(
                status_code=status.HTTP_504_GATEWAY_TIMEOUT,
                detail="termux-sms-send timed out.",
            ) from exc
        except subprocess.CalledProcessError as exc:
            logger.error(
                "termux-sms-send failed rc=%s stderr=%s",
                exc.returncode,
                (exc.stderr or "").strip(),
            )
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail="termux-sms-send failed to send SMS.",
            ) from exc

    logger.info("Sent SMS message_id=%s sim_slot=%s", message_id, payload.sim_slot)
    return SendSMSResponse(
        status="sent",
        message_id=message_id,
        phone=payload.phone,
        sim_slot=payload.sim_slot,
    )
