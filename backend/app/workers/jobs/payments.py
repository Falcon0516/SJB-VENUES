"""ARQ worker jobs for payment reconciliation and webhook retry processing."""

from typing import Any

from app.adapters.registry import get_adapters
from app.core.config import get_settings
from app.core.database import get_session_factory
from app.core.logging import get_logger
from app.core.redis import get_redis_client
from app.core.time import to_ist, utc_now
from app.modules.payments import reconcile
from app.modules.payments.webhooks import WebhookService

logger = get_logger("app.workers.jobs.payments")


async def reconcile_pending_payments_job(ctx: dict[str, Any]) -> dict[str, int]:
    """Daily reconciliation sweep comparing today's IST payments against provider state."""
    session_factory = ctx.get("session_factory") or get_session_factory()
    adapters = ctx.get("adapters") or get_adapters()
    today_ist = to_ist(utc_now()).date()

    async with session_factory() as db:
        report = await reconcile.reconcile_date(db, adapters, target_date=today_ist)
        logger.info(
            "worker_payment_reconciliation",
            date=str(today_ist),
            total=report.total_records,
            matched=report.matched_count,
            mismatches=report.mismatch_count,
        )
        return {
            "total": report.total_records,
            "matched": report.matched_count,
            "mismatches": report.mismatch_count,
        }


async def process_webhook_retry_job(
    ctx: dict[str, Any],
    raw_body_hex: str,
    signature: str,
    event_id: str | None = None,
) -> dict[str, Any]:
    """Retry processing a signed webhook payload asynchronously."""
    session_factory = ctx.get("session_factory") or get_session_factory()
    redis = ctx.get("redis") or get_redis_client()
    settings = ctx.get("settings") or get_settings()
    adapters = ctx.get("adapters") or get_adapters()

    async with session_factory() as db:
        return await WebhookService.handle_razorpay_webhook(
            db,
            redis,
            settings,
            adapters,
            raw_body=bytes.fromhex(raw_body_hex),
            signature=signature,
            event_id_header=event_id,
        )
