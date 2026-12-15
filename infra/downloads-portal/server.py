"""Lightweight HTTP API for the SJB Venue Hub /downloads/ portal.

Exposes:
  GET  /downloads/api/status  -> APK files metadata + latest GitHub Actions APK build status
  POST /downloads/api/build   -> Validates Team PIN and dispatches GitHub Actions APK build
"""

from __future__ import annotations

import hmac
import json
import os
import threading
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

PORT = int(os.environ.get("PORT", "8090"))
DOWNLOADS_DIR = Path(os.environ.get("DOWNLOADS_DIR", "/downloads"))
GITHUB_REPO = os.environ.get("GITHUB_REPO", "Falcon0516/SJB-VENUES").strip()
WORKFLOW_FILE = os.environ.get("GITHUB_WORKFLOW_FILE", "deploy.yml").strip()
GITHUB_TOKEN = os.environ.get("GITHUB_WORKFLOW_TOKEN", "").strip()
BUILD_PIN = os.environ.get("DOWNLOADS_BUILD_PIN", "").strip()

APK_CATALOG = [
    {
        "id": "renter-arm64",
        "app": "venue_booking_app",
        "app_name": "SJB Venue Booking",
        "abi": "arm64-v8a",
        "abi_label": "ARM64 (Recommended)",
        "abi_hint": "Modern Android phones (2018+)",
        "filename": "sjb-venue-booking-arm64.apk",
    },
    {
        "id": "renter-arm32",
        "app": "venue_booking_app",
        "app_name": "SJB Venue Booking",
        "abi": "armeabi-v7a",
        "abi_label": "ARM32 (32-bit)",
        "abi_hint": "Older / budget 32-bit Android phones",
        "filename": "sjb-venue-booking-arm32.apk",
    },
    {
        "id": "staff-arm64",
        "app": "staff_console",
        "app_name": "SJB Staff Console",
        "abi": "arm64-v8a",
        "abi_label": "ARM64 (Recommended)",
        "abi_hint": "Modern Android phones (2018+)",
        "filename": "sjb-staff-console-arm64.apk",
    },
    {
        "id": "staff-arm32",
        "app": "staff_console",
        "app_name": "SJB Staff Console",
        "abi": "armeabi-v7a",
        "abi_label": "ARM32 (32-bit)",
        "abi_hint": "Older / budget 32-bit Android phones",
        "filename": "sjb-staff-console-arm32.apk",
    },
]

_LOCK = threading.Lock()
_LAST_DISPATCH_TS: float = 0.0
_CACHE: dict[str, Any] = {"ts": 0.0, "data": None}
_CACHE_TTL_SEC = 5.0


def _github_request(
    path: str, *, method: str = "GET", body: dict[str, Any] | None = None
) -> tuple[int, Any]:
    if not GITHUB_TOKEN:
        raise RuntimeError("GITHUB_WORKFLOW_TOKEN is not configured on the server.")
    url = f"https://api.github.com{path}"
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {
        "Authorization": f"Bearer {GITHUB_TOKEN}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "sjb-downloads-portal",
    }
    if data is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return resp.status, (json.loads(raw) if raw.strip() else None)
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"GitHub API {exc.code}: {raw[:300]}") from exc


def _read_local_apks() -> tuple[list[dict[str, Any]], dict[str, Any] | None]:
    items: list[dict[str, Any]] = []
    for entry in APK_CATALOG:
        file_path = DOWNLOADS_DIR / entry["filename"]
        if file_path.is_file():
            stat = file_path.stat()
            updated_at = datetime.fromtimestamp(stat.st_mtime, tz=timezone.utc).isoformat()
            items.append(
                {
                    **entry,
                    "exists": True,
                    "size_bytes": stat.st_size,
                    "updated_at": updated_at,
                    "url": f"/downloads/{entry['filename']}",
                }
            )
        else:
            items.append(
                {
                    **entry,
                    "exists": False,
                    "size_bytes": 0,
                    "updated_at": None,
                    "url": None,
                }
            )

    manifest_path = DOWNLOADS_DIR / "manifest.json"
    manifest: dict[str, Any] | None = None
    if manifest_path.is_file():
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        except Exception:
            manifest = None
    return items, manifest


def _fetch_github_status() -> dict[str, Any]:
    now = time.monotonic()
    with _LOCK:
        cached = _CACHE["data"]
        if cached is not None and (now - _CACHE["ts"]) < _CACHE_TTL_SEC:
            return cached

    result: dict[str, Any] = {
        "configured": bool(GITHUB_TOKEN and BUILD_PIN),
        "latest_main": None,
        "latest_apk_run": None,
        "pending_spawn": (now - _LAST_DISPATCH_TS) < 15.0,
        "error": None,
    }

    if not GITHUB_TOKEN:
        result["error"] = "GITHUB_WORKFLOW_TOKEN not set on server."
        return result

    try:
        _, commit = _github_request(f"/repos/{GITHUB_REPO}/commits/main")
        if isinstance(commit, dict):
            msg = ((commit.get("commit") or {}).get("message") or "").splitlines()[0]
            date = ((commit.get("commit") or {}).get("committer") or {}).get("date")
            result["latest_main"] = {
                "sha": commit.get("sha", ""),
                "short_sha": commit.get("sha", "")[:7],
                "message": msg[:120],
                "date": date,
            }

        _, runs_data = _github_request(
            f"/repos/{GITHUB_REPO}/actions/workflows/{WORKFLOW_FILE}/runs?per_page=8"
        )
        runs = (runs_data or {}).get("workflow_runs") or []
        for run in runs:
            run_id = run.get("id")
            if not run_id:
                continue
            _, jobs_data = _github_request(
                f"/repos/{GITHUB_REPO}/actions/runs/{run_id}/jobs"
            )
            jobs = (jobs_data or {}).get("jobs") or []
            apk_job = next((j for j in jobs if j.get("name") == "Build Android APKs"), None)
            pub_job = next(
                (j for j in jobs if j.get("name") == "Publish APKs to VPS /downloads/"),
                None,
            )
            # Detect an APK run: either Build Android APKs ran/is running, or run is still queued/detecting via workflow_dispatch
            is_apk_run = False
            if apk_job and apk_job.get("conclusion") != "skipped":
                is_apk_run = True
            elif run.get("event") == "workflow_dispatch" and run.get("status") != "completed":
                is_apk_run = True

            if is_apk_run:
                active_step = None
                for job in (apk_job, pub_job):
                    if job and job.get("status") == "in_progress":
                        for st in job.get("steps") or []:
                            if st.get("status") == "in_progress":
                                active_step = f"{job.get('name')}: {st.get('name')}"
                                break
                result["latest_apk_run"] = {
                    "id": run_id,
                    "status": run.get("status"),
                    "conclusion": run.get("conclusion"),
                    "head_sha": (run.get("head_sha") or "")[:7],
                    "created_at": run.get("created_at"),
                    "updated_at": run.get("updated_at"),
                    "html_url": run.get("html_url"),
                    "active_step": active_step,
                    "apk_job_status": apk_job.get("status") if apk_job else None,
                    "apk_job_conclusion": apk_job.get("conclusion") if apk_job else None,
                    "publish_job_status": pub_job.get("status") if pub_job else None,
                    "publish_job_conclusion": pub_job.get("conclusion") if pub_job else None,
                }
                if run.get("status") in ("queued", "in_progress", "waiting", "pending"):
                    result["pending_spawn"] = False
                break
    except Exception as exc:
        result["error"] = str(exc)

    with _LOCK:
        _CACHE["ts"] = time.monotonic()
        _CACHE["data"] = result
    return result


class DownloadsHandler(BaseHTTPRequestHandler):
    server_version = "SJBDownloadsAPI/1.0"

    def log_message(self, format: str, *args: Any) -> None:
        return

    def _send_json(self, status: int, payload: dict[str, Any]) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        clean_path = self.path.split("?", 1)[0]
        if clean_path == "/downloads/api/healthz":
            self._send_json(HTTPStatus.OK, {"ok": True})
            return
        if clean_path == "/downloads/api/status":
            apks, manifest = _read_local_apks()
            gh = _fetch_github_status()
            self._send_json(
                HTTPStatus.OK,
                {
                    "apks": apks,
                    "manifest": manifest,
                    **gh,
                },
            )
            return
        self._send_json(HTTPStatus.NOT_FOUND, {"error": "Not found"})

    def do_POST(self) -> None:
        global _LAST_DISPATCH_TS
        clean_path = self.path.split("?", 1)[0]
        if clean_path != "/downloads/api/build":
            self._send_json(HTTPStatus.NOT_FOUND, {"error": "Not found"})
            return

        if not BUILD_PIN or not GITHUB_TOKEN:
            self._send_json(
                HTTPStatus.SERVICE_UNAVAILABLE,
                {"error": "Build trigger is not configured on the server yet."},
            )
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > 4096:
            self._send_json(HTTPStatus.BAD_REQUEST, {"error": "Invalid request body"})
            return

        try:
            payload = json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            self._send_json(HTTPStatus.BAD_REQUEST, {"error": "Invalid JSON"})
            return

        pin = str(payload.get("pin") or "").strip()
        if not pin or not hmac.compare_digest(pin, BUILD_PIN):
            self._send_json(HTTPStatus.UNAUTHORIZED, {"error": "Invalid Team Build PIN."})
            return

        with _LOCK:
            _CACHE["ts"] = 0.0
            _CACHE["data"] = None

        gh = _fetch_github_status()
        active = gh.get("latest_apk_run")
        if gh.get("pending_spawn") or (
            active and active.get("status") in ("queued", "in_progress", "waiting", "pending")
        ):
            self._send_json(
                HTTPStatus.CONFLICT,
                {
                    "error": "An APK build is already queued or running.",
                    "latest_apk_run": active,
                },
            )
            return

        try:
            _github_request(
                f"/repos/{GITHUB_REPO}/actions/workflows/{WORKFLOW_FILE}/dispatches",
                method="POST",
                body={
                    "ref": "main",
                    "inputs": {
                        "deploy_backend": False,
                        "deploy_web": False,
                        "build_apks": True,
                    },
                },
            )
            with _LOCK:
                _LAST_DISPATCH_TS = time.monotonic()
                _CACHE["ts"] = 0.0
                _CACHE["data"] = None
            self._send_json(
                HTTPStatus.ACCEPTED,
                {
                    "ok": True,
                    "message": "APK build triggered on GitHub Actions (ARM64 + ARM32).",
                },
            )
        except Exception as exc:
            self._send_json(
                HTTPStatus.BAD_GATEWAY,
                {"error": f"Failed to trigger build: {exc}"},
            )


if __name__ == "__main__":
    server = ThreadingHTTPServer(("0.0.0.0", PORT), DownloadsHandler)
    server.serve_forever()
