"""Reports service with Redis caching, RBAC venue scoping, background export jobs, and job metrics."""

import hashlib
import json
import uuid
from collections.abc import Awaitable
from datetime import datetime, timedelta
from typing import Any, cast

from arq.connections import RedisSettings, create_pool
from fastapi import status
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.database import new_uuid7
from app.core.enums import ErrorCode, PermissionCode
from app.core.errors import AppError
from app.core.time import ensure_utc, to_ist, utc_now
from app.modules.rbac.deps import StaffContext
from app.modules.reports import exporters, repository
from app.modules.reports.schemas import (
    AdminJobsResponse,
    CronScheduleInfo,
    DashboardResponse,
    ExportFormat,
    ExportJobAcceptedResponse,
    ExportJobStatusResponse,
    JobDeadLetterEntry,
    ReportFilters,
    ReportGroupBy,
    ReportResponse,
    ReportType,
)
from app.modules.settings import service as settings_service

REPORT_CACHE_TTL_SECONDS = 60
EXPORT_JOB_TTL_SECONDS = 24 * 3600


def normalize_report_window(
    from_dt: datetime | None,
    to_dt: datetime | None,
) -> tuple[datetime, datetime]:
    now_ist = to_ist(utc_now())
    default_to = ensure_utc(now_ist.replace(hour=23, minute=59, second=59, microsecond=0))
    default_from = ensure_utc(
        (now_ist - timedelta(days=30)).replace(hour=0, minute=0, second=0, microsecond=0)
    )
    resolved_from = ensure_utc(from_dt) if from_dt else default_from
    resolved_to = ensure_utc(to_dt) if to_dt else default_to
    if resolved_to < resolved_from:
        raise AppError(
            ErrorCode.VALIDATION_ERROR,
            "'to' must be greater than or equal to 'from'.",
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    return resolved_from, resolved_to


def _cache_key(
    report_type: ReportType,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
    group_by: ReportGroupBy,
) -> str:
    payload = json.dumps(
        {
            "type": report_type.value,
            "from": from_dt.isoformat(),
            "to": to_dt.isoformat(),
            "venue_id": str(venue_id) if venue_id else None,
            "scope": [str(v) for v in sorted(allowed_venue_ids)] if allowed_venue_ids is not None else None,
            "group_by": group_by.value,
        },
        sort_keys=True,
    )
    digest = hashlib.sha256(payload.encode("utf-8")).hexdigest()[:24]
    return f"reports:v1:{report_type.value}:{digest}"


async def get_dashboard(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    refresh: bool = False,
) -> DashboardResponse:
    scope_key = (
        "all"
        if staff.assigned_venue_ids is None
        else hashlib.sha256(
            ",".join(str(v) for v in sorted(staff.assigned_venue_ids)).encode()
        ).hexdigest()[:12]
    )
    cache_key = f"reports:v1:dashboard:{scope_key}"
    if not refresh:
        cached = await redis.get(cache_key)
        if cached is not None:
            return DashboardResponse.model_validate_json(cached)

    resp = await repository.fetch_dashboard_data(
        db,
        allowed_venue_ids=staff.assigned_venue_ids,
    )
    await redis.set(cache_key, resp.model_dump_json(), ex=30)
    return resp


async def get_report(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    report_type: ReportType,
    from_dt: datetime | None = None,
    to_dt: datetime | None = None,
    venue_id: uuid.UUID | None = None,
    group_by: ReportGroupBy = ReportGroupBy.MONTH,
    refresh: bool = False,
) -> ReportResponse:
    if report_type == ReportType.EXECUTIVE_SUMMARY and not staff.has_permission(
        PermissionCode.REPORTS_EXECUTIVE
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Executive reports require reports.executive permission.",
            details={"required_permission": PermissionCode.REPORTS_EXECUTIVE.value},
            status_code=status.HTTP_403_FORBIDDEN,
        )

    if venue_id is not None:
        staff.assert_venue_access(venue_id)

    resolved_from, resolved_to = normalize_report_window(from_dt, to_dt)
    c_key = _cache_key(
        report_type,
        from_dt=resolved_from,
        to_dt=resolved_to,
        venue_id=venue_id,
        allowed_venue_ids=staff.assigned_venue_ids,
        group_by=group_by,
    )
    if not refresh:
        cached = await redis.get(c_key)
        if cached is not None:
            return ReportResponse.model_validate_json(cached)

    data_model: Any
    if report_type == ReportType.UTILISATION:
        data_model = await repository.fetch_utilisation_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.REVENUE:
        data_model = await repository.fetch_revenue_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
            group_by=group_by,
        )
    elif report_type == ReportType.PEAK_HOURS:
        data_model = await repository.fetch_peak_hours_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.APPROVAL_TURNAROUND:
        data_model = await repository.fetch_approval_turnaround_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.INTERNAL_VS_EXTERNAL:
        data_model = await repository.fetch_internal_vs_external_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.TOP_RENTERS:
        data_model = await repository.fetch_top_renters_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.CANCELLATIONS_AND_REFUNDS:
        data_model = await repository.fetch_cancellations_and_refunds_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )
    elif report_type == ReportType.DEPOSITS:
        dep_policy = await settings_service.get_setting_value(db, redis, "deposit.policy")
        release_h = int(dep_policy.get("release_after_hours", 72)) if isinstance(dep_policy, dict) else 72
        data_model = await repository.fetch_deposits_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
            release_after_hours=release_h,
        )
    else:
        data_model = await repository.fetch_executive_summary_report(
            db,
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            allowed_venue_ids=staff.assigned_venue_ids,
        )

    resp = ReportResponse(
        report_type=report_type,
        generated_at=utc_now(),
        filters=ReportFilters(
            from_dt=resolved_from,
            to_dt=resolved_to,
            venue_id=venue_id,
            group_by=group_by,
        ),
        data=data_model.model_dump(mode="json"),
    )
    await redis.set(c_key, resp.model_dump_json(), ex=REPORT_CACHE_TTL_SECONDS)
    return resp


async def generate_export_bytes(
    db: AsyncSession,
    redis: Redis,
    *,
    staff: StaffContext,
    report_type: ReportType,
    fmt: ExportFormat,
    from_dt: datetime | None,
    to_dt: datetime | None,
    venue_id: uuid.UUID | None,
    group_by: ReportGroupBy,
) -> tuple[bytes, str, str]:
    report = await get_report(
        db,
        redis,
        staff=staff,
        report_type=report_type,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue_id,
        group_by=group_by,
        refresh=True,
    )
    if fmt == ExportFormat.PDF:
        branding = await settings_service.get_setting_value(db, redis, "branding")
        data = await exporters.render_report_pdf(
            report, branding if isinstance(branding, dict) else {}
        )
        return data, "application/pdf", f"sjb-report-{report_type.value}.pdf"

    data = await exporters.render_report_xlsx(report)
    return (
        data,
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        f"sjb-report-{report_type.value}.xlsx",
    )


def _export_job_key(job_id: str) -> str:
    return f"reports:export_job:{job_id}"


async def enqueue_report_export(
    db: AsyncSession,
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    report_type: ReportType,
    fmt: ExportFormat,
    from_dt: datetime | None,
    to_dt: datetime | None,
    venue_id: uuid.UUID | None,
    group_by: ReportGroupBy,
) -> ExportJobAcceptedResponse:
    if report_type == ReportType.EXECUTIVE_SUMMARY and not staff.has_permission(
        PermissionCode.REPORTS_EXECUTIVE
    ):
        raise AppError(
            ErrorCode.FORBIDDEN,
            "Executive reports require reports.executive permission.",
            status_code=status.HTTP_403_FORBIDDEN,
        )
    if venue_id is not None:
        staff.assert_venue_access(venue_id)

    resolved_from, resolved_to = normalize_report_window(from_dt, to_dt)
    job_id = str(new_uuid7())
    now = utc_now()
    record = {
        "job_id": job_id,
        "report_type": report_type.value,
        "format": fmt.value,
        "status": "queued",
        "filename": f"sjb-report-{report_type.value}.{fmt.value}",
        "storage_key": None,
        "error": None,
        "created_at": now.isoformat(),
        "completed_at": None,
        "owner_id": str(staff.user.id),
    }
    await redis.set(_export_job_key(job_id), json.dumps(record), ex=EXPORT_JOB_TTL_SECONDS)

    params = {
        "from_dt": resolved_from.isoformat(),
        "to_dt": resolved_to.isoformat(),
        "venue_id": str(venue_id) if venue_id else None,
        "group_by": group_by.value,
        "allowed_venue_ids": [str(v) for v in staff.assigned_venue_ids]
        if staff.assigned_venue_ids is not None
        else None,
    }
    try:
        pool = await create_pool(RedisSettings.from_dsn(settings.redis_url))
        try:
            await pool.enqueue_job(
                "generate_report_export_job",
                job_id,
                report_type.value,
                fmt.value,
                params,
                str(staff.user.id),
            )
        finally:
            await pool.aclose()
    except Exception:
        # Execute inline if ARQ enqueue pool isn't reachable (e.g. isolated unit test)
        from app.workers.jobs.reports import run_report_export_inline

        await run_report_export_inline(
            db,
            redis,
            settings,
            adapters,
            job_id=job_id,
            report_type=report_type.value,
            fmt=fmt.value,
            params=params,
        )

    return ExportJobAcceptedResponse(
        job_id=job_id,
        status="queued",
        format=fmt,
        poll_url=f"{settings.api_prefix}/staff/reports/exports/{job_id}",
    )


async def get_export_job_status(
    redis: Redis,
    settings: Settings,
    adapters: AdapterRegistry,
    *,
    job_id: str,
) -> ExportJobStatusResponse:
    raw = await redis.get(_export_job_key(job_id))
    if raw is None:
        raise AppError(
            ErrorCode.NOT_FOUND,
            f"Export job '{job_id}' was not found or has expired.",
            status_code=status.HTTP_404_NOT_FOUND,
        )
    data = json.loads(raw)
    download_url: str | None = None
    if data.get("status") == "ready" and data.get("storage_key"):
        download_url = await adapters.storage.presign_get(
            bucket=settings.s3_private_bucket,
            key=str(data["storage_key"]),
            expires_in=600,
        )
    return ExportJobStatusResponse(
        job_id=data["job_id"],
        report_type=data["report_type"],
        format=ExportFormat(data["format"]),
        status=data["status"],
        filename=data.get("filename"),
        download_url=download_url,
        error=data.get("error"),
        created_at=datetime.fromisoformat(data["created_at"]),
        completed_at=(
            datetime.fromisoformat(data["completed_at"]) if data.get("completed_at") else None
        ),
    )


async def get_admin_jobs_status(redis: Redis) -> AdminJobsResponse:
    raw_metrics = await cast(Awaitable[dict[str, str]], redis.hgetall("jobs:metrics:summary"))
    metrics = {k: int(v) if str(v).isdigit() else v for k, v in raw_metrics.items()}
    dlq_raw = await cast(Awaitable[list[str]], redis.lrange("jobs:dlq", 0, 99))
    dead_letters: list[JobDeadLetterEntry] = []
    for item in dlq_raw:
        try:
            parsed = json.loads(item)
            dead_letters.append(JobDeadLetterEntry.model_validate(parsed))
        except Exception:
            continue

    schedules = [
        CronScheduleInfo(
            name="run_retention_cleanup_job",
            schedule="Daily 02:30 IST",
            description="Purge customiser history >30d, expired idempotency keys, and stale stream tokens.",
        ),
        CronScheduleInfo(
            name="sweep_pending_notifications_job",
            schedule="Every 5 minutes",
            description="Dispatch queued notifications with exponential backoff retry.",
        ),
        CronScheduleInfo(
            name="sweep_webhook_retries_job",
            schedule="Every 5 minutes",
            description="Retry failed webhook deliveries and move exhausted entries to DLQ.",
        ),
    ]
    return AdminJobsResponse(
        metrics=metrics,
        cron_schedules=schedules,
        dead_letters=dead_letters,
    )
