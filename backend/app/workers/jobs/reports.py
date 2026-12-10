"""Background report PDF/XLSX export generation job."""

import json
import time
import uuid
from datetime import datetime
from typing import Any

from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_session_factory
from app.core.redis import get_redis_client
from app.core.time import ensure_utc, utc_now
from app.modules.reports import exporters, repository
from app.modules.reports.schemas import (
    ExportFormat,
    ReportFilters,
    ReportGroupBy,
    ReportResponse,
    ReportType,
)
from app.modules.settings import service as settings_service
from app.workers.jobs.metrics import elapsed_ms, push_dead_letter, record_job_metric


def _export_job_key(job_id: str) -> str:
    return f"reports:export_job:{job_id}"


async def run_report_export_inline(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    job_id: str,
    report_type: str,
    fmt: str,
    params: dict[str, Any],
) -> dict[str, Any]:
    t0 = time.monotonic()
    r_type = ReportType(report_type)
    exp_fmt = ExportFormat(fmt)
    from_dt = ensure_utc(datetime.fromisoformat(str(params["from_dt"])))
    to_dt = ensure_utc(datetime.fromisoformat(str(params["to_dt"])))
    venue_id = uuid.UUID(str(params["venue_id"])) if params.get("venue_id") else None
    group_by = ReportGroupBy(str(params.get("group_by") or ReportGroupBy.MONTH.value))
    allowed_raw = params.get("allowed_venue_ids")
    allowed_venue_ids = (
        [uuid.UUID(str(v)) for v in allowed_raw] if isinstance(allowed_raw, list) else None
    )

    existing_raw = await redis.get(_export_job_key(job_id))
    record: dict[str, Any] = (
        json.loads(existing_raw)
        if existing_raw
        else {
            "job_id": job_id,
            "report_type": report_type,
            "format": fmt,
            "status": "processing",
            "filename": f"sjb-report-{report_type}.{fmt}",
            "storage_key": None,
            "error": None,
            "created_at": utc_now().isoformat(),
            "completed_at": None,
        }
    )
    record["status"] = "processing"
    await redis.set(_export_job_key(job_id), json.dumps(record), ex=24 * 3600)

    try:
        data_model: Any
        if r_type == ReportType.UTILISATION:
            data_model = await repository.fetch_utilisation_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.REVENUE:
            data_model = await repository.fetch_revenue_report(
                db,
                from_dt=from_dt,
                to_dt=to_dt,
                venue_id=venue_id,
                allowed_venue_ids=allowed_venue_ids,
                group_by=group_by,
            )
        elif r_type == ReportType.PEAK_HOURS:
            data_model = await repository.fetch_peak_hours_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.APPROVAL_TURNAROUND:
            data_model = await repository.fetch_approval_turnaround_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.INTERNAL_VS_EXTERNAL:
            data_model = await repository.fetch_internal_vs_external_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.TOP_RENTERS:
            data_model = await repository.fetch_top_renters_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.CANCELLATIONS_AND_REFUNDS:
            data_model = await repository.fetch_cancellations_and_refunds_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        elif r_type == ReportType.DEPOSITS:
            data_model = await repository.fetch_deposits_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )
        else:
            data_model = await repository.fetch_executive_summary_report(
                db, from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, allowed_venue_ids=allowed_venue_ids
            )

        report = ReportResponse(
            report_type=r_type,
            generated_at=utc_now(),
            filters=ReportFilters(
                from_dt=from_dt, to_dt=to_dt, venue_id=venue_id, group_by=group_by
            ),
            data=data_model.model_dump(mode="json"),
        )

        if exp_fmt == ExportFormat.PDF:
            branding = await settings_service.get_setting_value(db, redis, "branding")
            payload_bytes = await exporters.render_report_pdf(
                report, branding if isinstance(branding, dict) else {}
            )
            content_type = "application/pdf"
        else:
            payload_bytes = await exporters.render_report_xlsx(report)
            content_type = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

        storage_key = f"reports/exports/{job_id}.{exp_fmt.value}"
        await adapters.storage.put_bytes(
            bucket=settings.s3_private_bucket,
            key=storage_key,
            data=payload_bytes,
            content_type=content_type,
        )

        record["status"] = "ready"
        record["storage_key"] = storage_key
        record["completed_at"] = utc_now().isoformat()
        await redis.set(_export_job_key(job_id), json.dumps(record), ex=24 * 3600)
        await record_job_metric(
            redis, "generate_report_export_job", succeeded=True, duration_ms=elapsed_ms(t0)
        )
        return record
    except Exception as exc:
        record["status"] = "failed"
        record["error"] = str(exc)
        record["completed_at"] = utc_now().isoformat()
        await redis.set(_export_job_key(job_id), json.dumps(record), ex=24 * 3600)
        await record_job_metric(
            redis, "generate_report_export_job", succeeded=False, duration_ms=elapsed_ms(t0)
        )
        await push_dead_letter(
            redis,
            job_id=job_id,
            job_name="generate_report_export_job",
            error=str(exc),
            attempts=1,
            payload={"report_type": report_type, "format": fmt},
        )
        raise


async def generate_report_export_job(
    ctx: dict[Any, Any],
    job_id: str,
    report_type: str,
    fmt: str,
    params: dict[str, Any],
    _actor_id: str | None = None,
) -> dict[str, Any]:
    settings: Settings = ctx.get("settings") or get_settings()
    redis = get_redis_client()
    adapters = get_adapters()
    factory = get_session_factory()
    async with factory() as db:
        return await run_report_export_inline(
            db,
            redis,
            settings,
            adapters,
            job_id=job_id,
            report_type=report_type,
            fmt=fmt,
            params=params,
        )
