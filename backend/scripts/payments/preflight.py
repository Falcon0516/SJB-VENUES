"""Read-only Razorpay configuration preflight check (safe to run before start or deploy).

Usage:
    python backend/scripts/payments/preflight.py
    python backend/scripts/payments/preflight.py --check-api
"""

from __future__ import annotations

import argparse
import asyncio
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[2]
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.adapters.payment_provider import RazorpayPaymentProvider  # noqa: E402
from app.core.config import Settings, validate_razorpay_config  # noqa: E402
from app.core.enums import PaymentProviderType  # noqa: E402


def _load_settings() -> Settings:
    """Load Settings from backend/.env or repo root .env without echoing values."""
    for candidate in (Path(".env"), BACKEND_DIR / ".env", REPO_ROOT / ".env"):
        if candidate.is_file():
            return Settings(_env_file=candidate)
    return Settings()


async def _probe_razorpay_api(settings: Settings) -> tuple[bool, str]:
    provider = RazorpayPaymentProvider(
        settings.razorpay_key_id.strip(),
        settings.razorpay_key_secret.strip(),
        settings.razorpay_webhook_secret.strip(),
    )
    try:
        resp = await asyncio.wait_for(
            asyncio.to_thread(provider.client.order.all, {"count": 1}),
            timeout=10.0,
        )
    except TimeoutError:
        return False, "FAIL: Razorpay API probe timed out after 10s."
    except Exception as exc:
        return False, f"FAIL: Razorpay API authentication/connectivity check failed ({type(exc).__name__})."

    if not isinstance(resp, dict) or "items" not in resp:
        return False, "FAIL: Unexpected response shape from Razorpay order.all probe."
    return True, f"OK: Razorpay API credentials verified for mode={settings.razorpay_mode.upper()}."


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="SJB Venue Hub Razorpay preflight check")
    parser.add_argument(
        "--check-api",
        action="store_true",
        help="Execute one read-only Razorpay SDK call (order.all count=1) to verify API keys.",
    )
    args = parser.parse_args(argv)

    try:
        settings = _load_settings()
        validate_razorpay_config(settings)
    except Exception as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    print(settings.payment_summary_line())
    if settings.effective_demo_verify_fallback:
        print("WARNING: RAZORPAY_DEMO_VERIFY_FALLBACK=true (demo/staging only).")

    if not args.check_api:
        return 0

    if settings.payment_provider != PaymentProviderType.RAZORPAY:
        print(
            "FAIL: PAYMENT_PROVIDER is 'mock'; set PAYMENT_PROVIDER=razorpay with test/live keys to run --check-api.",
            file=sys.stderr,
        )
        return 1

    ok, message = asyncio.run(_probe_razorpay_api(settings))
    stream = sys.stdout if ok else sys.stderr
    print(message, file=stream)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
