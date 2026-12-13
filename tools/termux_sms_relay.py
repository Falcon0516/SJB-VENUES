"""Zero-dependency Android Termux outbound WebSocket SMS relay for SJB Venue Hub.

Connects outbound over WSS/HTTPS to the cloud VPS (`/api/v1/sms-gateway/ws`) so
no Tailscale or inbound port forwarding is needed on either the phone or VPS:
    export TERMUX_SMS_API_KEY="your-secret"
    export TERMUX_RELAY_WS_URL="wss://sjb.187.127.150.33.sslip.io/api/v1/sms-gateway/ws"
    python termux_sms_relay.py
"""

from __future__ import annotations

import base64
import fcntl
import hashlib
import json
import logging
import os
import re
import shutil
import socket
import ssl
import struct
import subprocess
import threading
import time
import uuid
from pathlib import Path
from typing import Any
from urllib.parse import quote, urlsplit

logger = logging.getLogger("termux_sms_relay")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

_WS_MAGIC_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
_PHONE_SEPARATOR_RE = re.compile(r"[\s\-().]+")
_E164_OR_LOCAL_RE = re.compile(r"^\+?[1-9][0-9]{6,14}$")
_sms_lock = threading.Lock()


def load_env_file(env_path: Path) -> None:
    """Load missing environment variables from a simple key=value file."""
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
    """Normalize and validate destination phone number."""
    cleaned = _PHONE_SEPARATOR_RE.sub("", raw_phone.strip())
    if not _E164_OR_LOCAL_RE.match(cleaned):
        raise ValueError("Invalid destination phone format.")
    return cleaned


def send_via_termux(
    *,
    phone: str,
    message: str,
    sim_slot: int | None = None,
) -> str:
    """Run termux-sms-send serialized under _sms_lock and return a message ID."""
    clean_phone = sanitize_phone(phone)
    clean_msg = message.strip()
    if not clean_msg:
        raise ValueError("Empty SMS body.")

    force_slot = os.environ.get("TERMUX_FORCE_SIM_SLOT", "0").strip().lower() in {
        "1",
        "true",
        "yes",
    }
    cmd = ["termux-sms-send", "-n", clean_phone]
    if force_slot and sim_slot in (0, 1):
        cmd.extend(["-s", str(sim_slot)])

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
        raise RuntimeError(
            stderr_txt or stdout_txt or f"termux-sms-send exited {result.returncode}"
        )

    for candidate in (stdout_txt, stderr_txt):
        if candidate.startswith("{"):
            try:
                parsed = json.loads(candidate)
                if isinstance(parsed, dict) and parsed.get("error"):
                    raise RuntimeError(str(parsed["error"]))
            except json.JSONDecodeError:
                pass

    return f"termux_{uuid.uuid4().hex[:12]}"


class _SimpleWSClient:
    """Minimal pure-stdlib RFC 6455 WebSocket client supporting ws:// and wss://."""

    def __init__(self, url: str, api_key: str) -> None:
        self.url = url
        self.api_key = api_key
        self._sock: socket.socket | ssl.SSLSocket | None = None
        self._send_lock = threading.Lock()
        self.closed = False

    def connect(self, timeout: float = 15.0) -> None:
        parsed = urlsplit(self.url)
        if parsed.scheme not in {"ws", "wss"}:
            raise ValueError(f"Unsupported WebSocket scheme: {parsed.scheme}")
        host = parsed.hostname or ""
        port = parsed.port or (443 if parsed.scheme == "wss" else 80)
        path = parsed.path or "/"
        sep = "&" if parsed.query else "?"
        target = f"{path}"
        if parsed.query:
            target = f"{target}?{parsed.query}"
        device = quote(os.environ.get("TERMUX_DEVICE_NAME", "android-termux"))
        target = f"{target}{sep}device={device}"

        raw_sock = socket.create_connection((host, port), timeout=timeout)
        raw_sock.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        if parsed.scheme == "wss":
            ca_file = os.environ.get("SSL_CERT_FILE")
            ctx = (
                ssl.create_default_context(cafile=ca_file)
                if ca_file and Path(ca_file).is_file()
                else ssl.create_default_context()
            )
            sock: socket.socket | ssl.SSLSocket = ctx.wrap_socket(
                raw_sock, server_hostname=host
            )
        else:
            sock = raw_sock
        sock.settimeout(30.0)

        sec_key = base64.b64encode(os.urandom(16)).decode("ascii")
        host_header = f"{host}:{port}" if parsed.port else host
        req = (
            f"GET {target} HTTP/1.1\r\n"
            f"Host: {host_header}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {sec_key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n"
            f"x-api-key: {self.api_key}\r\n"
            f"\r\n"
        )
        sock.sendall(req.encode("ascii"))

        buf = b""
        while b"\r\n\r\n" not in buf:
            chunk = sock.recv(4096)
            if not chunk:
                sock.close()
                raise ConnectionError("WebSocket handshake EOF")
            buf += chunk
            if len(buf) > 16384:
                sock.close()
                raise ConnectionError("WebSocket handshake headers too large")

        header_bytes, _, _ = buf.partition(b"\r\n\r\n")
        lines = header_bytes.decode("latin1").split("\r\n")
        if not lines or "101" not in lines[0]:
            sock.close()
            status_line = lines[0] if lines else ""
            raise ConnectionError(f"WebSocket handshake rejected: {status_line}")

        headers = {}
        for line in lines[1:]:
            if ":" in line:
                k, _, v = line.partition(":")
                headers[k.strip().lower()] = v.strip()

        expected_accept = base64.b64encode(
            hashlib.sha1((sec_key + _WS_MAGIC_GUID).encode("ascii")).digest()
        ).decode("ascii")
        if headers.get("sec-websocket-accept") != expected_accept:
            sock.close()
            raise ConnectionError("Invalid Sec-WebSocket-Accept header")

        self._sock = sock
        self.closed = False

    def _recv_exact(self, n: int) -> bytes:
        assert self._sock is not None
        out = bytearray()
        while len(out) < n:
            chunk = self._sock.recv(n - len(out))
            if not chunk:
                raise ConnectionError("WebSocket closed")
            out.extend(chunk)
        return bytes(out)

    def send_frame(self, opcode: int, data: bytes) -> None:
        if self._sock is None or self.closed:
            return
        mask = os.urandom(4)
        length = len(data)
        header = bytearray([0x80 | (opcode & 0x0F)])
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", length))
        header.extend(mask)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
        with self._send_lock:
            self._sock.sendall(bytes(header) + masked)

    def send_json(self, payload: dict[str, Any]) -> None:
        raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        self.send_frame(0x1, raw)

    def recv_json(self) -> dict[str, Any] | None:
        fragments: list[bytes] = []
        while True:
            b1, b2 = struct.unpack("!BB", self._recv_exact(2))
            fin = bool(b1 & 0x80)
            opcode = b1 & 0x0F
            masked = bool(b2 & 0x80)
            length = b2 & 0x7F
            if length == 126:
                (length,) = struct.unpack("!H", self._recv_exact(2))
            elif length == 127:
                (length,) = struct.unpack("!Q", self._recv_exact(8))
            mask_key = self._recv_exact(4) if masked else b""
            payload = self._recv_exact(length) if length else b""
            if masked:
                payload = bytes(b ^ mask_key[i % 4] for i, b in enumerate(payload))

            if opcode == 0x8:
                self.closed = True
                return None
            if opcode == 0x9:
                self.send_frame(0xA, payload)
                continue
            if opcode == 0xA:
                continue
            if opcode in {0x1, 0x2, 0x0}:
                fragments.append(payload)
                if fin:
                    full = b"".join(fragments)
                    parsed = json.loads(full.decode("utf-8"))
                    return parsed if isinstance(parsed, dict) else None

    def close(self) -> None:
        self.closed = True
        if self._sock is not None:
            try:
                self.send_frame(0x8, b"")
            except Exception:
                pass
            try:
                self._sock.close()
            except Exception:
                pass
            self._sock = None


def _dispatch_sms_async(client: _SimpleWSClient, job: dict[str, Any]) -> None:
    job_id = str(job.get("job_id") or "")
    phone = str(job.get("phone") or "")
    message = str(job.get("message") or "")
    raw_slot = job.get("sim_slot")
    sim_slot = (
        int(raw_slot)
        if isinstance(raw_slot, int) and raw_slot in (0, 1)
        else None
    )
    try:
        msg_id = send_via_termux(phone=phone, message=message, sim_slot=sim_slot)
        client.send_json(
            {"type": "sms_result", "job_id": job_id, "ok": True, "message_id": msg_id}
        )
        logger.info("Sent SMS job_id=%s phone=%s message_id=%s", job_id, phone, msg_id)
    except Exception as exc:
        logger.error("Failed SMS job_id=%s phone=%s error=%s", job_id, phone, exc)
        try:
            client.send_json(
                {
                    "type": "sms_result",
                    "job_id": job_id,
                    "ok": False,
                    "error": str(exc)[:300],
                }
            )
        except Exception:
            pass


def run_forever() -> None:
    lock_path = Path.home() / ".termux-sms-relay.lock"
    lock_fd = open(lock_path, "w", encoding="utf-8")
    try:
        fcntl.flock(lock_fd.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        logger.info("Another termux_sms_relay instance already holds lock; exiting cleanly.")
        return

    lock_fd.write(str(os.getpid()))
    lock_fd.flush()

    default_env = Path.home() / ".termux-sms.env"
    load_env_file(Path(os.environ.get("TERMUX_SMS_ENV_FILE", str(default_env))))
    ws_url = os.environ.get(
        "TERMUX_RELAY_WS_URL",
        "wss://sjb.187.127.150.33.sslip.io/api/v1/sms-gateway/ws",
    ).strip()
    api_key = os.environ.get("TERMUX_SMS_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError("TERMUX_SMS_API_KEY is not configured in ~/.termux-sms.env")

    backoff = 1.0
    while True:
        client = _SimpleWSClient(ws_url, api_key)
        stop_hb = threading.Event()
        try:
            logger.info("Connecting to %s", ws_url)
            client.connect(timeout=15.0)
            logger.info("Connected cleanly to SJB Venue Hub SMS relay")
            backoff = 1.0

            def _heartbeat(
                ev: threading.Event = stop_hb,
                ws: _SimpleWSClient = client,
            ) -> None:
                while not ev.wait(15.0):
                    if ws.closed:
                        break
                    try:
                        ws.send_json(
                            {
                                "type": "heartbeat",
                                "termux_sms_send_available": (
                                    shutil.which("termux-sms-send") is not None
                                ),
                            }
                        )
                    except Exception:
                        break

            hb_thread = threading.Thread(target=_heartbeat, daemon=True)
            hb_thread.start()
            client.send_json(
                {
                    "type": "heartbeat",
                    "termux_sms_send_available": (
                        shutil.which("termux-sms-send") is not None
                    ),
                }
            )

            while not client.closed:
                msg = client.recv_json()
                if msg is None:
                    break
                if msg.get("type") == "send_sms":
                    threading.Thread(
                        target=_dispatch_sms_async,
                        args=(client, msg),
                        daemon=True,
                    ).start()
        except Exception as exc:
            logger.warning(
                "Relay disconnected (%s); reconnecting in %.0fs", exc, backoff
            )
        finally:
            stop_hb.set()
            client.close()
        time.sleep(backoff)
        backoff = min(10.0, backoff * 1.5)


if __name__ == "__main__":
    run_forever()
