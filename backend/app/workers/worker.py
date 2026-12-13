"""ARQ worker entrypoint for SJB Venue Hub background jobs."""

from collections.abc import Sequence
from typing import Any, cast

from arq.connections import RedisSettings
from arq.cron import CronJob, cron
from arq.typing import WorkerCoroutine
from arq.worker import Function, Worker, func

import app.workers.jobs as jobs_pkg
from app.core.config import get_settings
from app.core.logging import configure_logging, get_logger
from app.modules.media.tasks import process_media_job
from app.workers.jobs.bookings import BOOKING_CRON_JOBS, BOOKING_JOB_FUNCTIONS
from app.workers.jobs.images import process_venue_media_variants_job
from app.workers.jobs.invoices import generate_invoice_pdf_job
from app.workers.jobs.notifications import (
    dispatch_event_notifications_job,
    dispatch_notification_job,
    sweep_pending_notifications_job,
)
from app.workers.jobs.payments import (
    process_webhook_retry_job,
    reconcile_pending_payments_job,
)
from app.workers.jobs.reports import generate_report_export_job
from app.workers.jobs.retention import run_retention_cleanup_job
from app.workers.jobs.sms_queue import drain_sms_queue_job, sweep_queued_sms_job
from app.workers.jobs.webhooks_retry import (
    retry_failed_webhook_job,
    sweep_webhook_retries_job,
)

logger = get_logger("app.workers.worker")


async def heartbeat(ctx: dict[Any, Any], *_args: Any, **_kwargs: Any) -> str:
    """Lightweight worker health job."""
    _ = ctx
    return "ok"


async def on_startup(ctx: dict[str, Any]) -> None:
    configure_logging(get_settings().log_level)
    ctx["settings"] = get_settings()
    logger.info(
        "arq_worker_started",
        function_count=len(WorkerSettings.functions),
        cron_count=len(WorkerSettings.cron_jobs),
    )


async def on_shutdown(ctx: dict[Any, Any]) -> None:
    _ = ctx
    logger.info("arq_worker_stopped")


def _dedupe_functions(items: Sequence[Any]) -> list[Function]:
    """Convert raw callables/Functions to ARQ Function objects, deduplicating by name."""
    seen: set[str] = set()
    result: list[Function] = []
    for item in items:
        fn_obj = item if isinstance(item, Function) else func(cast(WorkerCoroutine, item))
        if fn_obj.name in seen:
            continue
        seen.add(fn_obj.name)
        result.append(fn_obj)
    return result


def _dedupe_crons(items: Sequence[CronJob]) -> list[CronJob]:
    """Deduplicate ARQ CronJob entries preserving registration order."""
    seen: set[str] = set()
    result: list[CronJob] = []
    for job in items:
        key = job.name or f"cron:{job.coroutine.__qualname__}"
        if key in seen:
            continue
        seen.add(key)
        result.append(job)
    return result


_EVERY_5_MINUTES = {0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55}
_EXTRA_PKG_FUNCTIONS: Sequence[Any] = getattr(jobs_pkg, "WORKER_FUNCTIONS", ())
_EXTRA_PKG_CRONS: Sequence[CronJob] = getattr(jobs_pkg, "CRON_JOBS", ())


class WorkerSettings:
    functions: list[Function] = _dedupe_functions(
        [
            func(heartbeat),
            *BOOKING_JOB_FUNCTIONS,
            process_media_job,
            reconcile_pending_payments_job,
            process_webhook_retry_job,
            generate_invoice_pdf_job,
            dispatch_notification_job,
            sweep_pending_notifications_job,
            dispatch_event_notifications_job,
            process_venue_media_variants_job,
            generate_report_export_job,
            run_retention_cleanup_job,
            retry_failed_webhook_job,
            sweep_webhook_retries_job,
            drain_sms_queue_job,
            sweep_queued_sms_job,
            *_EXTRA_PKG_FUNCTIONS,
        ]
    )
    cron_jobs: list[CronJob] = _dedupe_crons(
        [
            *BOOKING_CRON_JOBS,
            # Daily 02:30 IST = 21:00 UTC
            cron(cast(WorkerCoroutine, run_retention_cleanup_job), hour=21, minute=0),
            cron(cast(WorkerCoroutine, sweep_pending_notifications_job), minute=_EVERY_5_MINUTES),
            cron(cast(WorkerCoroutine, sweep_webhook_retries_job), minute=_EVERY_5_MINUTES),
            cron(cast(WorkerCoroutine, sweep_queued_sms_job), minute=None),
            *_EXTRA_PKG_CRONS,
        ]
    )
    on_startup = on_startup
    on_shutdown = on_shutdown

    @staticmethod
    def redis_settings() -> RedisSettings:
        return RedisSettings.from_dsn(get_settings().redis_url)


def run_worker() -> None:
    settings = get_settings()
    configure_logging(settings.log_level)
    worker = Worker(
        functions=WorkerSettings.functions,
        cron_jobs=WorkerSettings.cron_jobs,
        on_startup=WorkerSettings.on_startup,
        on_shutdown=WorkerSettings.on_shutdown,
        redis_settings=RedisSettings.from_dsn(settings.redis_url),
    )
    worker.run()


if __name__ == "__main__":
    run_worker()
