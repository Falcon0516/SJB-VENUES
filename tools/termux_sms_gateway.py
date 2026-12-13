"""Zero-dependency Android Termux HTTP SMS gateway relay for SJB Venue Hub.

Runs natively on Python 3.10-3.14 inside Termux (no Rust/pydantic wheels needed):
    export TERMUX_SMS_API_KEY="your-strong-random-key"
    python termux_sms_gateway.py
"""

from __future__ import annotations

import hmac
import json
import logging
import os
import re
import shutil
import subprocess
import threading
import uuid
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

logger = logging.getLogger("termux_sms_gateway")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

_PHONE_SEPARATOR_RE = re.compile(r"[\s\-().]+")
_E164_OR_LOCAL_RE = re.compile(r"^\+?[1-9][0-9]{6,14}$")
_sms_lock = threading.Lock()


def load_env_file(env_path: Path) -> None:
    """Populate missing environment variables from a key=value file."""
    if not env_path.is_file():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        k = key.strip()
        v = value.strip().strip('"').strip("'")
        if k and k not in os.environ:
            os.environ[k] = v


def sanitize_phone(raw_phone: str) -> str:
    """Normalize and strictly validate a destination phone number."""
    cleaned = _PHONE_SEPARATOR_RE.sub("", raw_phone.strip())
    if not _E164_OR_LOCAL_RE.match(cleaned):
        raise ValueError(
            "Invalid phone number format; expected 7-15 digits with optional leading +."
        )
    return cleaned


def is_api_key_valid(provided_key: str | None) -> tuple[bool, int, str]:
    """Validate x-api-key header against TERMUX_SMS_API_KEY."""
    expected = os.environ.get("TERMUX_SMS_API_KEY", "").strip()
    if not expected:
        return (
            False,
            HTTPStatus.SERVICE_UNAVAILABLE,
            "Gateway API key is not configured.",
        )
    if not provided_key or not hmac.compare_digest(
        provided_key.encode("utf-8"), expected.encode("utf-8")
    ):
        return False, HTTPStatus.UNAUTHORIZED, "Invalid or missing API key."
    return True, HTTPStatus.OK, ""


def send_via_termux(
    *,
    phone: str,
    message: str,
    sim_slot: int | None = None,
) -> dict[str, Any]:
    """Execute termux-sms-send safely under a thread lock."""
    clean_phone = sanitize_phone(phone)
    clean_msg = message.strip()
    if not clean_msg:
        raise ValueError("SMS message body cannot be empty.")
    if len(clean_msg) > 1600:
        raise ValueError("SMS message body exceeds 1600 characters.")

    force_slot = os.environ.get("TERMUX_FORCE_SIM_SLOT", "0").strip().lower() in {
        "1",
        "true",
        "yes",
    }
    cmd = ["termux-sms-send", "-n", clean_phone]
    used_slot: int | None = None
    if force_slot and sim_slot in (0, 1):
        cmd.extend(["-s", str(sim_slot)])
        used_slot = sim_slot

    message_id = f"termux_{uuid.uuid4().hex[:12]}"
    with _sms_lock:
        result = subprocess.run(
            cmd,
            input=clean_msg,
            capture_output=True,
            text=True,
            timeout=20,
        )

    stdout_txt = (result.stdout or "").strip()
    stderr_txt = (result.stderr or "").strip()
    if result.returncode != 0:
        msg = stderr_txt or stdout_txt or f"termux-sms-send exited {result.returncode}"
        raise RuntimeError(msg)

    # termux-api sometimes prints {"error": "..."} on stdout while exiting 0
    for candidate in (stdout_txt, stderr_txt):
        if candidate.startswith("{"):
            try:
                parsed = json.loads(candidate)
                if isinstance(parsed, dict) and parsed.get("error"):
                    raise RuntimeError(str(parsed["error"]))
            except json.JSONDecodeError:
                pass

    logger.info(
        "Sent SMS message_id=%s phone=%s slot=%s", message_id, clean_phone, used_slot
    )
    return {
        "status": "sent",
        "message_id": message_id,
        "phone": clean_phone,
        "sim_slot": used_slot,
    }


class TermuxSMSHandler(BaseHTTPRequestHandler):
    """HTTP handler exposing GET /healthz and POST /send-sms."""

    server_version = "TermuxSMSGateway/1.1"

    def log_message(self, fmt: str, *args: object) -> None:
        logger.info("%s - %s", self.address_string(), fmt % args)

    def _send_json(self, code: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        if self.path.split("?")[0] != "/healthz":
            self._send_json(HTTPStatus.NOT_FOUND, {"detail": "Not found"})
            return
        self._send_json(
            HTTPStatus.OK,
            {
                "status": "ok",
                "termux_sms_send_available": (
                    shutil.which("termux-sms-send") is not None
                ),
                "force_sim_slot": (
                    os.environ.get("TERMUX_FORCE_SIM_SLOT", "0") == "1"
                ),
            },
        )

    def do_POST(self) -> None:
        if self.path.split("?")[0] != "/send-sms":
            self._send_json(HTTPStatus.NOT_FOUND, {"detail": "Not found"})
            return

        ok, err_code, err_msg = is_api_key_valid(self.headers.get("x-api-key"))
        if not ok:
            self._send_json(err_code, {"detail": err_msg})
            return

        content_len = int(self.headers.get("Content-Length") or 0)
        if content_len <= 0 or content_len > 65536:
            self._send_json(
                HTTPStatus.BAD_REQUEST, {"detail": "Invalid request body size."}
            )
            return

        try:
            raw_body = self.rfile.read(content_len)
            payload = json.loads(raw_body.decode("utf-8"))
        except Exception:
            self._send_json(HTTPStatus.BAD_REQUEST, {"detail": "Invalid JSON payload."})
            return

        if not isinstance(payload, dict):
            self._send_json(
                HTTPStatus.UNPROCESSABLE_ENTITY, {"detail": "JSON object required."}
            )
            return

        phone = str(payload.get("phone") or "")
        message = str(payload.get("message") or "")
        raw_slot = payload.get("sim_slot")
        sim_slot = (
            int(raw_slot)
            if isinstance(raw_slot, int) and raw_slot in (0, 1)
            else None
        )

        try:
            result = send_via_termux(phone=phone, message=message, sim_slot=sim_slot)
            self._send_json(HTTPStatus.OK, result)
        except ValueError as exc:
            self._send_json(HTTPStatus.UNPROCESSABLE_ENTITY, {"detail": str(exc)})
        except FileNotFoundError:
            logger.error("termux-sms-send binary not found")
            self._send_json(
                HTTPStatus.INTERNAL_SERVER_ERROR,
                {"detail": "termux-sms-send is not installed on this device."},
            )
        except subprocess.TimeoutExpired:
            self._send_json(
                HTTPStatus.GATEWAY_TIMEOUT,
                {"detail": "termux-sms-send timed out."},
            )
        except Exception as exc:
            logger.error("termux-sms-send failed: %s", exc)
            self._send_json(HTTPStatus.BAD_GATEWAY, {"detail": str(exc)})


def main() -> None:
    default_env = Path.home() / ".termux-sms.env"
    env_file = Path(os.environ.get("TERMUX_SMS_ENV_FILE", str(default_env)))
    load_env_file(env_file)
    host = os.environ.get("TERMUX_SMS_HOST", "0.0.0.0").strip() or "0.0.0.0"
    port = int(os.environ.get("TERMUX_SMS_PORT", "8080"))

    if not os.environ.get("TERMUX_SMS_API_KEY", "").strip():
        logger.warning(
            "TERMUX_SMS_API_KEY is empty; /send-sms returns 503 until configured."
        )

    server = ThreadingHTTPServer((host, port), TermuxSMSHandler)
    logger.info("Listening on http://%s:%s (single SMS sender lock active)", host, port)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
