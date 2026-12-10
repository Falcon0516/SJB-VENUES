"""FastAPI router for staff dashboard, operational/executive reports, exports, and admin jobs."""

import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, Query, Response, status
from fastapi.responses import ORJSONResponse
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry, get_adapters
from app.core.config import Settings, get_settings
from app.core.database import get_db
from app.core.enums import PermissionCode
from app.core.redis import get_redis
from app.modules.rbac.deps import StaffContext, require_permission
from app.modules.reports import service
from app.modules.reports.schemas import (
    AdminJobsResponse,
    DashboardResponse,
    ExportFormat,
    ExportJobAcceptedResponse,
    ExportJobStatusResponse,
    ReportGroupBy,
    ReportResponse,
    ReportType,
)

router = APIRouter(tags=["Reports"])


@router.get(
    "/staff/dashboard",
    response_model=DashboardResponse,
    operation_id="staff_dashboard_get",
    summary="Staff dashboard KPIs, SLA alerts, today's schedule, upcoming week, and activity",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
    },
)
async def get_staff_dashboard(
    refresh: bool = Query(default=False, description="Bypass short-lived Redis cache"),
    staff: StaffContext = Depends(require_permission(PermissionCode.REPORTS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> DashboardResponse:
    """Return staff KPI tiles with sparklines and operational queues scoped by role/venue."""
    return await service.get_dashboard(db, redis, staff=staff, refresh=refresh)


@router.get(
    "/staff/reports/exports/{job_id}",
    response_model=ExportJobStatusResponse,
    operation_id="staff_reports_export_status",
    summary="Check background report export status and signed download URL",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
        404: {"description": "Export job not found"},
    },
)
async def get_report_export_status(
    job_id: str,
    _staff: StaffContext = Depends(require_permission(PermissionCode.REPORTS_VIEW)),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> ExportJobStatusResponse:
    """Poll status and retrieve a presigned download URL for an asynchronous report export."""
    return await service.get_export_job_status(redis, settings, adapters, job_id=job_id)


@router.get(
    "/staff/reports/{report_type}/export",
    operation_id="staff_reports_export",
    summary="Export a report as PDF or Excel (XLSX), synchronously or via background job",
    responses={
        200: {"description": "Report file stream (PDF or XLSX)"},
        202: {"model": ExportJobAcceptedResponse, "description": "Background export queued"},
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
        422: {"description": "Invalid parameters"},
    },
)
async def export_staff_report(
    report_type: ReportType,
    format: ExportFormat = Query(default=ExportFormat.PDF),
    from_dt: datetime | None = Query(default=None, alias="from"),
    to_dt: datetime | None = Query(default=None, alias="to"),
    venue: uuid.UUID | None = Query(default=None),
    group_by: ReportGroupBy = Query(default=ReportGroupBy.MONTH),
    async_mode: bool = Query(
        default=False,
        alias="async",
        description="Run export as an ARQ background job and return job poll URL.",
    ),
    staff: StaffContext = Depends(require_permission(PermissionCode.REPORTS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
    settings: Settings = Depends(get_settings),
    adapters: AdapterRegistry = Depends(get_adapters),
) -> Response:
    """Generate and stream a PDF or XLSX report, or enqueue a background export job."""
    if async_mode:
        accepted = await service.enqueue_report_export(
            db,
            redis,
            settings,
            adapters,
            staff=staff,
            report_type=report_type,
            fmt=format,
            from_dt=from_dt,
            to_dt=to_dt,
            venue_id=venue,
            group_by=group_by,
        )
        return ORJSONResponse(
            status_code=status.HTTP_202_ACCEPTED,
            content=accepted.model_dump(mode="json"),
        )

    data, media_type, filename = await service.generate_export_bytes(
        db,
        redis,
        staff=staff,
        report_type=report_type,
        fmt=format,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue,
        group_by=group_by,
    )
    return Response(
        content=data,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.get(
    "/staff/reports/{report_type}",
    response_model=ReportResponse,
    operation_id="staff_reports_get",
    summary="Fetch aggregated operational or executive report data",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden"},
        422: {"description": "Invalid date range or report type"},
    },
)
async def get_staff_report(
    report_type: ReportType,
    from_dt: datetime | None = Query(default=None, alias="from"),
    to_dt: datetime | None = Query(default=None, alias="to"),
    venue: uuid.UUID | None = Query(default=None),
    group_by: ReportGroupBy = Query(default=ReportGroupBy.MONTH),
    refresh: bool = Query(default=False),
    staff: StaffContext = Depends(require_permission(PermissionCode.REPORTS_VIEW)),
    db: AsyncSession = Depends(get_db),
    redis: Redis = Depends(get_redis),
) -> ReportResponse:
    """Compute and return aggregated report data for the requested report type and filters."""
    return await service.get_report(
        db,
        redis,
        staff=staff,
        report_type=report_type,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue,
        group_by=group_by,
        refresh=refresh,
    )


@router.get(
    "/admin/jobs",
    response_model=AdminJobsResponse,
    operation_id="admin_jobs_list",
    summary="View background worker metrics, cron schedules, and failed-job dead letter list",
    responses={
        401: {"description": "Unauthenticated"},
        403: {"description": "Forbidden (Super Admin only)"},
    },
)
async def list_admin_jobs(
    _staff: StaffContext = Depends(require_permission(PermissionCode.CONFIG_INTEGRATIONS)),
    redis: Redis = Depends(get_redis),
) -> AdminJobsResponse:
    """Expose ARQ worker metrics, cron schedules, and failed job dead letters to Super Admin."""
    return await service.get_admin_jobs_status(redis)
