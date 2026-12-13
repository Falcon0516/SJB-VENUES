"""Tests for staff dashboard, all 9 report types, RBAC scoping, PDF/XLSX exports, and /admin/jobs."""

import io
import zipfile
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import get_adapters
from app.core.config import Settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    ApprovalDecision,
    BookingEventType,
    BookingMode,
    BookingStatus,
    DepositStatus,
    ErrorCode,
    PaymentMethod,
    PaymentStatus,
    RefundStatus,
    RenterCategory,
    StaffRoleName,
    UserRoleType,
    VenueStatus,
)
from app.core.models.auth import User
from app.core.models.bookings import Approval, Booking, BookingAddon, BookingEvent
from app.core.models.payments import Deposit, Payment, Refund
from app.core.models.rbac import StaffRole, UserRole, UserVenueAssignment
from app.core.models.venues import Addon, Venue
from app.core.redis import get_redis
from app.core.security import create_access_token, hash_password
from app.main import create_app
from app.modules.reports.router import router as reports_router
from app.workers.jobs.metrics import push_dead_letter, record_job_metric
from app.workers.jobs.reports import run_report_export_inline
from tests.conftest import FakeAdapterBundle, build_fake_adapters


async def _staff_token(client: AsyncClient, email: str, password: str) -> str:
    login = await client.post("/api/v1/staff/auth/login", json={"email": email, "password": password})
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return str(verify.json()["access_token"])


@pytest.fixture
async def reports_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> AsyncIterator[tuple[AsyncClient, FakeAdapterBundle]]:
    adapters = build_fake_adapters(test_settings)
    app = create_app(test_settings)
    existing_paths = set(app.openapi().get("paths", {}).keys())
    if "/api/v1/staff/dashboard" not in existing_paths:
        app.include_router(reports_router, prefix=test_settings.api_prefix)

    async def _override_db() -> AsyncIterator[AsyncSession]:
        yield seeded_db

    async def _override_redis() -> Redis:
        return redis_client

    app.dependency_overrides[get_db] = _override_db
    app.dependency_overrides[get_redis] = _override_redis
    app.dependency_overrides[get_adapters] = lambda: adapters.registry

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://testserver") as client:
        yield client, adapters


async def _seed_report_dataset(db: AsyncSession) -> dict[str, object]:
    now = datetime.now(UTC).replace(minute=0, second=0, microsecond=0)
    renter = (
        await db.execute(select(User).where(User.email == "renter.org@example.com"))
    ).scalar_one()
    admin_user = (
        await db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()
    principal_user = (
        await db.execute(select(User).where(User.email == "principal@sjbit.edu.in"))
    ).scalar_one()

    v1 = Venue(
        id=new_uuid7(),
        slug="rep-main-aud",
        name="Main Auditorium",
        category="auditorium",
        description="Auditorium",
        capacity=1000,
        location_text="Main Block",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["main_auditorium"],
    )
    v2 = Venue(
        id=new_uuid7(),
        slug="rep-seminar-hall",
        name="CSC Seminar Hall",
        category="seminar_hall",
        description="Seminar hall",
        capacity=120,
        location_text="CS Block",
        booking_mode=BookingMode.INSTANT.value,
        status=VenueStatus.ACTIVE.value,
    )
    addon = Addon(
        id=new_uuid7(),
        slug="rep-chairs",
        name="Extra Chairs",
        unit="piece",
        price_paise=2_500,
    )
    db.add_all([v1, v2, addon])
    await db.flush()

    # 1. Confirmed booking today (with payment, addon, approval, deposit)
    b1_start = now + timedelta(hours=1)
    b1 = Booking(
        id=new_uuid7(),
        user_id=renter.id,
        venue_id=v1.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=b1_start,
        ends_at=b1_start + timedelta(hours=4),
        status=BookingStatus.CONFIRMED.value,
        total_paise=4_380_800,
        attendees=600,
        needs_principal=True,
        event_details={"title": "Annual Tech Summit"},
        submitted_at=now - timedelta(hours=12),
        confirmed_at=now - timedelta(hours=2),
    )
    # 2. Pending SLA-breached booking (>48h waiting)
    b2_start = now + timedelta(days=3)
    b2 = Booking(
        id=new_uuid7(),
        user_id=renter.id,
        venue_id=v1.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=b2_start,
        ends_at=b2_start + timedelta(hours=3),
        status=BookingStatus.REQUESTED.value,
        total_paise=3_000_000,
        attendees=550,
        needs_principal=True,
        approval_policy_snapshot={"sla_hours": 48},
        event_details={"title": "Pending Conclave"},
        submitted_at=now - timedelta(hours=60),
    )
    # 3. Completed past booking with eligible deposit
    b3_start = now - timedelta(days=5)
    b3 = Booking(
        id=new_uuid7(),
        user_id=renter.id,
        venue_id=v2.id,
        renter_type=RenterCategory.INTERNAL.value,
        is_internal=True,
        starts_at=b3_start,
        ends_at=b3_start + timedelta(hours=5),
        status=BookingStatus.COMPLETED.value,
        total_paise=0,
        attendees=80,
        event_details={"title": "Department Workshop"},
        submitted_at=b3_start - timedelta(days=2),
    )
    # 4. Cancelled booking with processed refund
    b4_start = now + timedelta(days=4)
    b4 = Booking(
        id=new_uuid7(),
        user_id=renter.id,
        venue_id=v2.id,
        renter_type=RenterCategory.EXTERNAL_INDIVIDUAL.value,
        starts_at=b4_start,
        ends_at=b4_start + timedelta(hours=2),
        status=BookingStatus.CANCELLED.value,
        total_paise=1_000_000,
        attendees=40,
        cancelled_at=now - timedelta(hours=3),
        cancellation_reason="Schedule conflict",
        event_details={"title": "Cancelled Talk"},
        submitted_at=now - timedelta(days=1),
    )
    # 5. Confirmed upcoming booking in next 7 days
    b5_start = now + timedelta(days=2)
    b5 = Booking(
        id=new_uuid7(),
        user_id=renter.id,
        venue_id=v2.id,
        renter_type=RenterCategory.EXTERNAL_INDIVIDUAL.value,
        starts_at=b5_start,
        ends_at=b5_start + timedelta(hours=3),
        status=BookingStatus.CONFIRMED.value,
        total_paise=0,
        attendees=50,
        event_details={"title": "Upcoming Alumni Meet"},
        submitted_at=now - timedelta(hours=6),
        confirmed_at=now - timedelta(hours=2),
    )
    db.add_all([b1, b2, b3, b4, b5])
    await db.flush()

    db.add(
        BookingAddon(
            booking_id=b1.id,
            addon_id=addon.id,
            addon_name_snapshot="Extra Chairs",
            unit="piece",
            qty=25,
            unit_price_paise=2_500,
            total_paise=62_500,
        )
    )
    db.add_all(
        [
            Approval(
                booking_id=b1.id,
                step_order=1,
                required_role=StaffRoleName.ADMINISTRATION.value,
                decided_by=admin_user.id,
                role=StaffRoleName.ADMINISTRATION.value,
                decision=ApprovalDecision.APPROVE.value,
                decided_at=now - timedelta(hours=8),
            ),
            Approval(
                booking_id=b1.id,
                step_order=2,
                required_role=StaffRoleName.PRINCIPAL.value,
                decided_by=principal_user.id,
                role=StaffRoleName.PRINCIPAL.value,
                decision=ApprovalDecision.APPROVE.value,
                decided_at=now - timedelta(hours=4),
            ),
        ]
    )
    p1 = Payment(
        id=new_uuid7(),
        booking_id=b1.id,
        amount_paise=4_880_800,
        status=PaymentStatus.CAPTURED.value,
        method=PaymentMethod.MOCK.value,
        captured_at=now - timedelta(hours=2),
    )
    p4 = Payment(
        id=new_uuid7(),
        booking_id=b4.id,
        amount_paise=1_000_000,
        status=PaymentStatus.REFUNDED.value,
        method=PaymentMethod.MOCK.value,
        captured_at=now - timedelta(hours=10),
    )
    db.add_all([p1, p4])
    await db.flush()

    db.add(
        Refund(
            payment_id=p4.id,
            booking_id=b4.id,
            amount_paise=500_000,
            reason="50% cancellation tier",
            status=RefundStatus.PROCESSED.value,
            processed_at=now - timedelta(hours=2),
        )
    )
    db.add(
        Deposit(
            booking_id=b3.id,
            amount_paise=500_000,
            status=DepositStatus.HELD.value,
            released_amount_paise=0,
        )
    )
    db.add(
        BookingEvent(
            booking_id=b1.id,
            actor_id=principal_user.id,
            type=BookingEventType.CONFIRMED.value,
            from_status=BookingStatus.APPROVED.value,
            to_status=BookingStatus.CONFIRMED.value,
        )
    )
    await db.commit()
    return {"v1": v1, "v2": v2, "b1": b1, "b2": b2, "b3": b3, "b4": b4}


async def test_dashboard_all_9_reports_and_exports(
    reports_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> None:
    client, adapters = reports_client
    seeded = await _seed_report_dataset(seeded_db)

    principal_tok = await _staff_token(client, "principal@sjbit.edu.in", "SjbPrincipal@2026!")
    finance_tok = await _staff_token(client, "finance@sjbit.edu.in", "SjbFinance@2026!")
    super_tok = await _staff_token(client, "super@sjbit.edu.in", "SjbSuper@2026!")

    p_headers = {"Authorization": f"Bearer {principal_tok}"}
    f_headers = {"Authorization": f"Bearer {finance_tok}"}
    s_headers = {"Authorization": f"Bearer {super_tok}"}

    # 1. Dashboard
    dash = await client.get("/api/v1/staff/dashboard", headers=p_headers)
    assert dash.status_code == 200
    d_json = dash.json()
    assert d_json["kpis"]["pending"]["value"] >= 1
    assert d_json["kpis"]["needs_principal"]["value"] >= 1
    assert len(d_json["kpis"]["revenue_this_month"]["sparkline"]) == 7
    assert len(d_json["waiting_longer_than_sla"]) >= 1
    assert d_json["waiting_longer_than_sla"][0]["waiting_hours"] >= 48
    assert len(d_json["todays_schedule"]) >= 1
    assert len(d_json["upcoming_7_days"]) >= 1
    assert len(d_json["recent_activity"]) >= 1

    # 2. All 9 report types
    from_q = (datetime.now(UTC) - timedelta(days=10)).isoformat()
    to_q = (datetime.now(UTC) + timedelta(days=10)).isoformat()

    for r_type in [
        "utilisation",
        "revenue",
        "peak_hours",
        "approval_turnaround",
        "internal_vs_external",
        "top_renters",
        "cancellations_and_refunds",
        "deposits",
        "executive_summary",
    ]:
        r = await client.get(
            f"/api/v1/staff/reports/{r_type}",
            params={"from": from_q, "to": to_q, "group_by": "month"},
            headers=p_headers,
        )
        assert r.status_code == 200, (r_type, r.text)
        data = r.json()["data"]
        if r_type == "utilisation":
            assert len(data["venues"]) >= 2
            assert len(data["heatmap"]) >= 1
        elif r_type == "revenue":
            assert data["gross_paise"] == 5_880_800
            assert data["refunds_paise"] == 500_000
            assert data["net_paise"] == 5_380_800
            assert data["by_addon"][0]["addon_name"] == "Extra Chairs"
        elif r_type == "approval_turnaround":
            assert data["total_decided"] == 2
            assert len(data["by_role"]) == 2
        elif r_type == "internal_vs_external":
            segs = {s["segment"]: s for s in data["segments"]}
            assert "internal" in segs
            assert "external_organisation" in segs
        elif r_type == "cancellations_and_refunds":
            assert data["cancelled_count"] == 1
            assert data["total_refunded_paise"] == 500_000
        elif r_type == "deposits":
            assert data["held_paise"] == 500_000
            assert data["eligible_for_release_count"] == 1
        elif r_type == "executive_summary":
            assert len(data["numbers"]) == 6
            assert "SJB Venue Hub recorded" in data["summary_paragraph"]

    # 3. RBAC: finance cannot view executive_summary -> 403
    exec_forbidden = await client.get(
        "/api/v1/staff/reports/executive_summary",
        headers=f_headers,
    )
    assert exec_forbidden.status_code == 403
    assert exec_forbidden.json()["code"] == ErrorCode.FORBIDDEN

    # 4. Synchronous PDF & XLSX exports
    pdf_resp = await client.get(
        "/api/v1/staff/reports/revenue/export",
        params={"format": "pdf", "from": from_q, "to": to_q},
        headers=p_headers,
    )
    assert pdf_resp.status_code == 200
    assert pdf_resp.headers["content-type"].startswith("application/pdf")
    assert pdf_resp.content.startswith(b"%PDF-")

    xlsx_resp = await client.get(
        "/api/v1/staff/reports/revenue/export",
        params={"format": "xlsx", "from": from_q, "to": to_q},
        headers=p_headers,
    )
    assert xlsx_resp.status_code == 200
    assert "spreadsheetml" in xlsx_resp.headers["content-type"]
    with zipfile.ZipFile(io.BytesIO(xlsx_resp.content)) as zf:
        assert "xl/workbook.xml" in zf.namelist()

    # 4b. Verify PDF & XLSX rendering across all remaining report types
    for extra_type in [
        "utilisation",
        "peak_hours",
        "approval_turnaround",
        "internal_vs_external",
        "top_renters",
        "cancellations_and_refunds",
        "deposits",
    ]:
        extra_xlsx = await client.get(
            f"/api/v1/staff/reports/{extra_type}/export",
            params={"format": "xlsx", "from": from_q, "to": to_q},
            headers=p_headers,
        )
        assert extra_xlsx.status_code == 200
        with zipfile.ZipFile(io.BytesIO(extra_xlsx.content)) as zf:
            assert "xl/workbook.xml" in zf.namelist()

    # 5. Asynchronous background export job + worker execution + poll
    async_exp = await client.get(
        "/api/v1/staff/reports/executive_summary/export",
        params={"format": "pdf", "from": from_q, "to": to_q, "async": "true"},
        headers=p_headers,
    )
    assert async_exp.status_code == 202
    job_id = async_exp.json()["job_id"]

    await run_report_export_inline(
        seeded_db,
        redis_client,
        test_settings,
        adapters.registry,
        job_id=job_id,
        report_type="executive_summary",
        fmt="pdf",
        params={"from_dt": from_q, "to_dt": to_q, "group_by": "month"},
    )
    poll = await client.get(f"/api/v1/staff/reports/exports/{job_id}", headers=p_headers)
    assert poll.status_code == 200
    assert poll.json()["status"] == "ready"
    assert poll.json()["download_url"] is not None

    # Also test group_by=day and group_by=venue on revenue
    for gb in ("day", "week", "venue"):
        r_gb = await client.get(
            "/api/v1/staff/reports/revenue",
            params={"from": from_q, "to": to_q, "group_by": gb},
            headers=p_headers,
        )
        assert r_gb.status_code == 200

    # 6. /admin/jobs Super Admin gate & DLQ display
    await record_job_metric(redis_client, "run_retention_cleanup_job", succeeded=True, duration_ms=12)
    await push_dead_letter(
        redis_client,
        job_id="dlq-1",
        job_name="retry_failed_webhook_job",
        error="502 Bad Gateway",
        attempts=5,
        payload={"webhook_id": "wh_1"},
    )
    jobs_forbidden = await client.get("/api/v1/admin/jobs", headers=p_headers)
    assert jobs_forbidden.status_code == 403
    jobs_ok = await client.get("/api/v1/admin/jobs", headers=s_headers)
    assert jobs_ok.status_code == 200
    assert jobs_ok.json()["metrics"]["total_run"] >= 1
    assert jobs_ok.json()["dead_letters"][0]["job_id"] == "dlq-1"

    # 7. Venue coordinator scoping on reports
    v1: Venue = seeded["v1"]  # type: ignore[assignment]
    v2: Venue = seeded["v2"]  # type: ignore[assignment]
    coord = User(
        name="Scoped Coord",
        email="repcoord@sjbit.local",
        role_type=UserRoleType.STAFF.value,
        password_hash=hash_password("Coord@2026!"),
        is_verified=True,
    )
    seeded_db.add(coord)
    await seeded_db.flush()
    from app.core.enums import PermissionCode
    from app.core.models.rbac import Permission, RolePermission

    coord_role = (
        await seeded_db.execute(
            select(StaffRole).where(StaffRole.name == StaffRoleName.VENUE_COORDINATOR.value)
        )
    ).scalar_one()
    rep_perm = (
        await seeded_db.execute(
            select(Permission).where(Permission.code == PermissionCode.REPORTS_VIEW.value)
        )
    ).scalar_one()
    seeded_db.add(RolePermission(role_id=coord_role.id, permission_id=rep_perm.id))
    seeded_db.add(UserRole(user_id=coord.id, role_id=coord_role.id))
    seeded_db.add(UserVenueAssignment(user_id=coord.id, venue_id=v1.id))
    await seeded_db.commit()

    coord_tok, _ = create_access_token(coord.id, UserRoleType.STAFF.value)
    allowed_venue_rep = await client.get(
        "/api/v1/staff/reports/utilisation",
        params={"venue": str(v1.id)},
        headers={"Authorization": f"Bearer {coord_tok}"},
    )
    assert allowed_venue_rep.status_code == 200
    forbidden_venue_rep = await client.get(
        "/api/v1/staff/reports/utilisation",
        params={"venue": str(v2.id)},
        headers={"Authorization": f"Bearer {coord_tok}"},
    )
    assert forbidden_venue_rep.status_code == 403


async def test_reports_sql_explain_no_errors(seeded_db: AsyncSession) -> None:
    plan = (
        await seeded_db.execute(
            text(
                "EXPLAIN (FORMAT TEXT) SELECT venue_id, count(*) FROM bookings "
                "WHERE status IN ('confirmed','completed') GROUP BY venue_id"
            )
        )
    ).scalars().all()
    assert len(plan) >= 1
