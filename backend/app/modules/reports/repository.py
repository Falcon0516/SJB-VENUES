"""Bounded SQL aggregation queries for staff dashboard and operational/executive reports."""

import uuid
from collections import defaultdict
from datetime import UTC, datetime, timedelta
from typing import Any

from sqlalchemy import String, case, cast, func, literal, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    BookingStatus,
    DepositStatus,
    PaymentStatus,
    RefundStatus,
    VenueStatus,
)
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Booking, BookingAddon, BookingEvent
from app.core.models.payments import Deposit, Payment, Refund
from app.core.models.venues import Venue
from app.core.money import format_inr
from app.core.time import ensure_utc, to_ist, utc_now
from app.modules.reports.schemas import (
    ApprovalTurnaroundReportData,
    CancellationsAndRefundsReportData,
    CancellationStatusCount,
    DashboardResponse,
    DepositItemRow,
    DepositsReportData,
    ExecutiveHeadlineNumbers,
    ExecutiveSummaryReportData,
    HeatmapCell,
    InternalVsExternalReportData,
    KpiTile,
    PeakHourBucket,
    PeakHoursReportData,
    PeakWeekdayBucket,
    RecentActivityItem,
    RenterSegmentRow,
    ReportGroupBy,
    RevenueByAddonRow,
    RevenueByVenueRow,
    RevenuePeriodRow,
    RevenueReportData,
    ScheduleBookingItem,
    SlaWaitingItem,
    TopRenterRow,
    TopRentersReportData,
    TurnaroundByRoleRow,
    UtilisationReportData,
    VenueUtilisationRow,
)

_ACTIVE_OCCUPANCY_STATUSES = (
    BookingStatus.APPROVED.value,
    BookingStatus.PAYMENT_PENDING.value,
    BookingStatus.CONFIRMED.value,
    BookingStatus.COMPLETED.value,
)

_PENDING_REQUEST_STATUSES = (
    BookingStatus.REQUESTED.value,
    BookingStatus.UNDER_REVIEW.value,
    BookingStatus.NEEDS_CHANGES.value,
)

_PAID_PAYMENT_STATUSES = (
    PaymentStatus.CAPTURED.value,
    PaymentStatus.REFUNDED.value,
    PaymentStatus.PARTIALLY_REFUNDED.value,
)

_WEEKDAY_LABELS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]


def _effective_venue_ids(
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> list[uuid.UUID] | None:
    if venue_id is not None:
        return [venue_id]
    return allowed_venue_ids


def _venue_filter_clause(column: Any, scoped_ids: list[uuid.UUID] | None) -> list[Any]:
    if scoped_ids is None:
        return []
    if not scoped_ids:
        return [literal(False)]
    return [column.in_(scoped_ids)]


def _operating_hours_per_day(hours_cfg: dict[str, Any] | None) -> float:
    if not hours_cfg:
        return 12.0
    total = 0.0
    open_days = 0
    for day_cfg in hours_cfg.values():
        if not isinstance(day_cfg, dict) or day_cfg.get("closed"):
            continue
        try:
            oh, om = map(int, str(day_cfg.get("open", "08:00")).split(":"))
            ch, cm = map(int, str(day_cfg.get("close", "20:00")).split(":"))
            hrs = max(0.0, (ch * 60 + cm - (oh * 60 + om)) / 60.0)
            total += hrs
            open_days += 1
        except ValueError:
            total += 12.0
            open_days += 1
    return (total / 7.0) if open_days else 10.0


def _pct_delta(current: float, previous: float) -> float | None:
    if previous <= 0:
        return 100.0 if current > 0 else 0.0
    return round(((current - previous) / previous) * 100.0, 1)


async def fetch_dashboard_data(
    db: AsyncSession,
    *,
    allowed_venue_ids: list[uuid.UUID] | None = None,
) -> DashboardResponse:
    now_utc = utc_now()
    now_ist = to_ist(now_utc)
    today_start_ist = now_ist.replace(hour=0, minute=0, second=0, microsecond=0)
    today_end_ist = today_start_ist + timedelta(days=1)
    today_start_utc = ensure_utc(today_start_ist)
    today_end_utc = ensure_utc(today_end_ist)
    seven_days_end_utc = ensure_utc(today_start_ist + timedelta(days=8))

    month_start_ist = today_start_ist.replace(day=1)
    prev_month_end_ist = month_start_ist
    prev_month_start_ist = (month_start_ist - timedelta(days=1)).replace(day=1)
    month_start_utc = ensure_utc(month_start_ist)
    prev_month_start_utc = ensure_utc(prev_month_start_ist)
    prev_month_end_utc = ensure_utc(prev_month_end_ist)

    spark_start_utc = ensure_utc(today_start_ist - timedelta(days=6))

    b_filters = _venue_filter_clause(Booking.venue_id, allowed_venue_ids)
    v_filters = [Venue.status == VenueStatus.ACTIVE.value, Venue.archived_at.is_(None)]
    if allowed_venue_ids is not None:
        v_filters.extend(_venue_filter_clause(Venue.id, allowed_venue_ids))

    # 1. Single SQL aggregate for pending, needs_principal, today's events, monthly utilisation hours
    kpi_stmt = select(
        func.count().filter(Booking.status.in_(_PENDING_REQUEST_STATUSES)).label("pending_count"),
        func.count()
        .filter(
            Booking.status.in_(_PENDING_REQUEST_STATUSES),
            Booking.needs_principal.is_(True),
        )
        .label("needs_principal_count"),
        func.count()
        .filter(
            Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES),
            Booking.starts_at < today_end_utc,
            Booking.ends_at > today_start_utc,
        )
        .label("todays_events_count"),
        func.coalesce(
            func.sum(
                case(
                    (
                        (Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES))
                        & (Booking.starts_at >= month_start_utc)
                        & (Booking.starts_at < today_end_utc),
                        func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0,
                    ),
                    else_=0.0,
                )
            ),
            0.0,
        ).label("month_booked_hours"),
        func.coalesce(
            func.sum(
                case(
                    (
                        (Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES))
                        & (Booking.starts_at >= prev_month_start_utc)
                        & (Booking.starts_at < prev_month_end_utc),
                        func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0,
                    ),
                    else_=0.0,
                )
            ),
            0.0,
        ).label("prev_month_booked_hours"),
    ).where(*b_filters)
    kpi_row = (await db.execute(kpi_stmt)).one()

    # 2. Active venues capacity hours for utilisation
    venues = list((await db.execute(select(Venue).where(*v_filters))).scalars().all())
    daily_cap_hours = sum(_operating_hours_per_day(v.hours) for v in venues) or 12.0
    days_in_month_elapsed = max(1, (today_start_ist.date() - month_start_ist.date()).days + 1)
    days_in_prev_month = max(1, (prev_month_end_ist.date() - prev_month_start_ist.date()).days)
    cur_util = min(
        100.0,
        round((float(kpi_row.month_booked_hours) / (daily_cap_hours * days_in_month_elapsed)) * 100.0, 1),
    )
    prev_util = min(
        100.0,
        round((float(kpi_row.prev_month_booked_hours) / (daily_cap_hours * days_in_prev_month)) * 100.0, 1),
    )

    # 3. Revenue this month vs prev month (single aggregate on Payment + Refund)
    pay_stmt = (
        select(
            func.coalesce(
                func.sum(
                    case(
                        (
                            Payment.captured_at >= month_start_utc,
                            Payment.amount_paise,
                        ),
                        else_=0,
                    )
                ),
                0,
            ).label("cur_gross"),
            func.coalesce(
                func.sum(
                    case(
                        (
                            (Payment.captured_at >= prev_month_start_utc)
                            & (Payment.captured_at < prev_month_end_utc),
                            Payment.amount_paise,
                        ),
                        else_=0,
                    )
                ),
                0,
            ).label("prev_gross"),
        )
        .select_from(Payment)
        .join(Booking, Booking.id == Payment.booking_id)
        .where(Payment.status.in_(_PAID_PAYMENT_STATUSES), *b_filters)
    )
    pay_row = (await db.execute(pay_stmt)).one()

    ref_stmt = (
        select(
            func.coalesce(
                func.sum(
                    case(
                        (
                            func.coalesce(Refund.processed_at, Refund.created_at) >= month_start_utc,
                            Refund.amount_paise,
                        ),
                        else_=0,
                    )
                ),
                0,
            ).label("cur_ref"),
            func.coalesce(
                func.sum(
                    case(
                        (
                            (func.coalesce(Refund.processed_at, Refund.created_at) >= prev_month_start_utc)
                            & (func.coalesce(Refund.processed_at, Refund.created_at) < prev_month_end_utc),
                            Refund.amount_paise,
                        ),
                        else_=0,
                    )
                ),
                0,
            ).label("prev_ref"),
        )
        .select_from(Refund)
        .join(Booking, Booking.id == Refund.booking_id)
        .where(Refund.status == RefundStatus.PROCESSED.value, *b_filters)
    )
    ref_row = (await db.execute(ref_stmt)).one()

    cur_net_rev = max(0, int(pay_row.cur_gross) - int(ref_row.cur_ref))
    prev_net_rev = max(0, int(pay_row.prev_gross) - int(ref_row.prev_ref))

    # 4. 7-day sparklines (2 bounded group-by queries)
    ist_day_expr = func.date(func.timezone("Asia/Kolkata", Booking.created_at))
    b_spark_rows = (
        await db.execute(
            select(
                ist_day_expr.label("day"),
                func.count().filter(Booking.status.in_(_PENDING_REQUEST_STATUSES)).label("pending"),
                func.count().filter(Booking.needs_principal.is_(True)).label("principal"),
                func.count().filter(Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES)).label("events"),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES),
                                func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0,
                            ),
                            else_=0.0,
                        )
                    ),
                    0.0,
                ).label("hours"),
            )
            .where(Booking.created_at >= spark_start_utc, *b_filters)
            .group_by(ist_day_expr)
        )
    ).all()
    b_spark_map = {r.day: r for r in b_spark_rows}

    p_day_expr = func.date(func.timezone("Asia/Kolkata", Payment.captured_at))
    p_spark_rows = (
        await db.execute(
            select(
                p_day_expr.label("day"),
                func.coalesce(func.sum(Payment.amount_paise), 0).label("gross"),
            )
            .select_from(Payment)
            .join(Booking, Booking.id == Payment.booking_id)
            .where(
                Payment.status.in_(_PAID_PAYMENT_STATUSES),
                Payment.captured_at >= spark_start_utc,
                *b_filters,
            )
            .group_by(p_day_expr)
        )
    ).all()
    p_spark_map = {r.day: int(r.gross) for r in p_spark_rows}

    spark_days = [(today_start_ist - timedelta(days=i)).date() for i in range(6, -1, -1)]
    pending_spark = [int(b_spark_map[d].pending) if d in b_spark_map else 0 for d in spark_days]
    principal_spark = [int(b_spark_map[d].principal) if d in b_spark_map else 0 for d in spark_days]
    events_spark = [int(b_spark_map[d].events) if d in b_spark_map else 0 for d in spark_days]
    rev_spark = [p_spark_map.get(d, 0) for d in spark_days]
    util_spark = [
        min(
            100.0,
            round(((float(b_spark_map[d].hours) if d in b_spark_map else 0.0) / daily_cap_hours) * 100.0, 1),
        )
        for d in spark_days
    ]

    kpis = {
        "pending": KpiTile(
            key="pending",
            label="Pending Requests",
            value=int(kpi_row.pending_count),
            formatted=str(int(kpi_row.pending_count)),
            delta_percent=None,
            sparkline=pending_spark,
        ),
        "needs_principal": KpiTile(
            key="needs_principal",
            label="Needs Principal",
            value=int(kpi_row.needs_principal_count),
            formatted=str(int(kpi_row.needs_principal_count)),
            delta_percent=None,
            sparkline=principal_spark,
        ),
        "todays_events": KpiTile(
            key="todays_events",
            label="Today's Events",
            value=int(kpi_row.todays_events_count),
            formatted=str(int(kpi_row.todays_events_count)),
            delta_percent=None,
            sparkline=events_spark,
        ),
        "revenue_this_month": KpiTile(
            key="revenue_this_month",
            label="Revenue This Month",
            value=cur_net_rev,
            formatted=format_inr(cur_net_rev),
            delta_percent=_pct_delta(float(cur_net_rev), float(prev_net_rev)),
            sparkline=rev_spark,
        ),
        "utilisation": KpiTile(
            key="utilisation",
            label="Utilisation",
            value=cur_util,
            formatted=f"{cur_util:.1f}%",
            delta_percent=round(cur_util - prev_util, 1),
            sparkline=util_spark,
        ),
    }

    # 5. Requests waiting longer than SLA
    pending_rows = (
        await db.execute(
            select(Booking, Venue.name.label("venue_name"), User.name.label("renter_name"))
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .where(Booking.status.in_(_PENDING_REQUEST_STATUSES), *b_filters)
            .order_by(func.coalesce(Booking.submitted_at, Booking.created_at).asc())
            .limit(50)
        )
    ).all()

    waiting_sla: list[SlaWaitingItem] = []
    for b, venue_name, renter_name in pending_rows:
        submitted = ensure_utc(b.submitted_at or b.created_at)
        snap = b.approval_policy_snapshot or {}
        sla_hours = int(snap.get("sla_hours") or 48)
        waiting_hours = round((now_utc - submitted).total_seconds() / 3600.0, 1)
        if waiting_hours >= sla_hours:
            waiting_sla.append(
                SlaWaitingItem(
                    booking_id=b.id,
                    reference=b.reference,
                    venue_id=b.venue_id,
                    venue_name=venue_name,
                    renter_name=renter_name,
                    status=b.status,
                    needs_principal=b.needs_principal,
                    waiting_hours=waiting_hours,
                    sla_hours=sla_hours,
                    submitted_at=submitted,
                )
            )
        if len(waiting_sla) >= 25:
            break

    # 6. Today's schedule
    today_rows = (
        await db.execute(
            select(Booking, Venue.name.label("venue_name"), User.name.label("renter_name"))
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .where(
                Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES),
                Booking.starts_at < today_end_utc,
                Booking.ends_at > today_start_utc,
                *b_filters,
            )
            .order_by(Booking.starts_at.asc())
            .limit(50)
        )
    ).all()
    todays_schedule = [
        ScheduleBookingItem(
            booking_id=b.id,
            reference=b.reference,
            venue_id=b.venue_id,
            venue_name=venue_name,
            renter_name=renter_name,
            title=str((b.event_details or {}).get("title") or "Venue Event"),
            status=b.status,
            starts_at=b.starts_at,
            ends_at=b.ends_at,
            attendees=b.attendees,
            is_internal=b.is_internal,
        )
        for b, venue_name, renter_name in today_rows
    ]

    # 7. Upcoming 7 days
    upcoming_rows = (
        await db.execute(
            select(Booking, Venue.name.label("venue_name"), User.name.label("renter_name"))
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .where(
                Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES),
                Booking.starts_at >= today_end_utc,
                Booking.starts_at < seven_days_end_utc,
                *b_filters,
            )
            .order_by(Booking.starts_at.asc())
            .limit(50)
        )
    ).all()
    upcoming_7_days = [
        ScheduleBookingItem(
            booking_id=b.id,
            reference=b.reference,
            venue_id=b.venue_id,
            venue_name=venue_name,
            renter_name=renter_name,
            title=str((b.event_details or {}).get("title") or "Venue Event"),
            status=b.status,
            starts_at=b.starts_at,
            ends_at=b.ends_at,
            attendees=b.attendees,
            is_internal=b.is_internal,
        )
        for b, venue_name, renter_name in upcoming_rows
    ]

    # 8. Recent activity
    activity_rows = (
        await db.execute(
            select(
                BookingEvent,
                Booking.reference.label("booking_reference"),
                Venue.name.label("venue_name"),
                User.name.label("actor_name"),
            )
            .join(Booking, Booking.id == BookingEvent.booking_id)
            .join(Venue, Venue.id == Booking.venue_id)
            .outerjoin(User, User.id == BookingEvent.actor_id)
            .where(*b_filters)
            .order_by(BookingEvent.created_at.desc())
            .limit(20)
        )
    ).all()
    recent_activity = [
        RecentActivityItem(
            id=ev.id,
            booking_id=ev.booking_id,
            booking_reference=b_ref,
            venue_name=v_name,
            event_type=ev.type,
            actor_name=actor_name,
            from_status=ev.from_status,
            to_status=ev.to_status,
            note=ev.note,
            created_at=ev.created_at,
        )
        for ev, b_ref, v_name, actor_name in activity_rows
    ]

    return DashboardResponse(
        generated_at=now_utc,
        kpis=kpis,
        waiting_longer_than_sla=waiting_sla,
        todays_schedule=todays_schedule,
        upcoming_7_days=upcoming_7_days,
        recent_activity=recent_activity,
    )


async def fetch_utilisation_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> UtilisationReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    v_filters = [Venue.archived_at.is_(None), *_venue_filter_clause(Venue.id, scoped_ids)]
    venues = list((await db.execute(select(Venue).where(*v_filters).order_by(Venue.sort_order))).scalars().all())

    b_filters = [
        Booking.status.in_(_ACTIVE_OCCUPANCY_STATUSES),
        Booking.starts_at < to_dt,
        Booking.ends_at > from_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]

    agg_rows = (
        await db.execute(
            select(
                Booking.venue_id,
                func.count().label("cnt"),
                func.coalesce(
                    func.sum(func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0),
                    0.0,
                ).label("hours"),
            )
            .where(*b_filters)
            .group_by(Booking.venue_id)
        )
    ).all()
    agg_map = {r.venue_id: (int(r.cnt), float(r.hours)) for r in agg_rows}

    days_in_range = max(1.0, (to_dt - from_dt).total_seconds() / 86400.0)
    venue_rows: list[VenueUtilisationRow] = []
    total_booked = 0.0
    total_available = 0.0

    for v in venues:
        cnt, booked_h = agg_map.get(v.id, (0, 0.0))
        avail_h = round(_operating_hours_per_day(v.hours) * days_in_range, 1)
        util_pct = min(100.0, round((booked_h / avail_h) * 100.0, 1)) if avail_h > 0 else 0.0
        total_booked += booked_h
        total_available += avail_h
        venue_rows.append(
            VenueUtilisationRow(
                venue_id=v.id,
                venue_name=v.name,
                booking_count=cnt,
                booked_hours=round(booked_h, 2),
                available_hours=avail_h,
                utilisation_percent=util_pct,
            )
        )

    # Heatmap: weekday x hour in IST using bounded SQL aggregation
    ist_start = func.timezone("Asia/Kolkata", Booking.starts_at)
    wd_expr = cast(func.extract("isodow", ist_start), String)
    hr_expr = cast(func.extract("hour", ist_start), String)
    hm_rows = (
        await db.execute(
            select(
                wd_expr.label("isodow"),
                hr_expr.label("hr"),
                func.count().label("cnt"),
                func.coalesce(
                    func.sum(func.extract("epoch", Booking.ends_at - Booking.starts_at) / 60.0),
                    0,
                ).label("mins"),
            )
            .where(*b_filters)
            .group_by(wd_expr, hr_expr)
        )
    ).all()

    heatmap = [
        HeatmapCell(
            weekday=(int(float(r.isodow)) - 1) % 7,
            weekday_label=_WEEKDAY_LABELS[(int(float(r.isodow)) - 1) % 7],
            hour=int(float(r.hr)),
            booking_count=int(r.cnt),
            booked_minutes=int(round(float(r.mins))),
        )
        for r in hm_rows
    ]

    overall_pct = (
        min(100.0, round((total_booked / total_available) * 100.0, 1))
        if total_available > 0
        else 0.0
    )
    return UtilisationReportData(
        overall_utilisation_percent=overall_pct,
        total_booked_hours=round(total_booked, 2),
        total_available_hours=round(total_available, 2),
        venues=venue_rows,
        heatmap=heatmap,
    )


async def fetch_revenue_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
    group_by: ReportGroupBy,
) -> RevenueReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = _venue_filter_clause(Booking.venue_id, scoped_ids)

    # 1. By venue (Payments + Refunds aggregated via SQL)
    pay_venue_rows = (
        await db.execute(
            select(
                Venue.id.label("venue_id"),
                Venue.name.label("venue_name"),
                func.count(func.distinct(Booking.id)).label("booking_count"),
                func.coalesce(func.sum(Payment.amount_paise), 0).label("gross_paise"),
            )
            .select_from(Payment)
            .join(Booking, Booking.id == Payment.booking_id)
            .join(Venue, Venue.id == Booking.venue_id)
            .where(
                Payment.status.in_(_PAID_PAYMENT_STATUSES),
                func.coalesce(Payment.captured_at, Payment.created_at) >= from_dt,
                func.coalesce(Payment.captured_at, Payment.created_at) <= to_dt,
                *b_filters,
            )
            .group_by(Venue.id, Venue.name)
        )
    ).all()

    ref_venue_rows = (
        await db.execute(
            select(
                Booking.venue_id.label("venue_id"),
                func.coalesce(func.sum(Refund.amount_paise), 0).label("refunds_paise"),
            )
            .select_from(Refund)
            .join(Booking, Booking.id == Refund.booking_id)
            .where(
                Refund.status == RefundStatus.PROCESSED.value,
                func.coalesce(Refund.processed_at, Refund.created_at) >= from_dt,
                func.coalesce(Refund.processed_at, Refund.created_at) <= to_dt,
                *b_filters,
            )
            .group_by(Booking.venue_id)
        )
    ).all()
    ref_by_venue = {r.venue_id: int(r.refunds_paise) for r in ref_venue_rows}

    by_venue: list[RevenueByVenueRow] = []
    total_gross = 0
    total_refunds = 0
    for r in pay_venue_rows:
        gross = int(r.gross_paise)
        refs = ref_by_venue.get(r.venue_id, 0)
        total_gross += gross
        total_refunds += refs
        by_venue.append(
            RevenueByVenueRow(
                venue_id=r.venue_id,
                venue_name=r.venue_name,
                booking_count=int(r.booking_count),
                gross_paise=gross,
                refunds_paise=refs,
                net_paise=gross - refs,
            )
        )
    by_venue.sort(key=lambda x: x.net_paise, reverse=True)

    # 2. By add-on
    addon_rows = (
        await db.execute(
            select(
                BookingAddon.addon_name_snapshot,
                func.coalesce(func.sum(BookingAddon.qty), 0).label("qty"),
                func.coalesce(func.sum(BookingAddon.total_paise), 0).label("total_paise"),
            )
            .select_from(BookingAddon)
            .join(Booking, Booking.id == BookingAddon.booking_id)
            .where(
                Booking.status.in_(
                    (BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value)
                ),
                Booking.starts_at >= from_dt,
                Booking.starts_at <= to_dt,
                *b_filters,
            )
            .group_by(BookingAddon.addon_name_snapshot)
            .order_by(func.sum(BookingAddon.total_paise).desc())
            .limit(25)
        )
    ).all()
    by_addon = [
        RevenueByAddonRow(
            addon_name=r.addon_name_snapshot,
            qty=int(r.qty),
            total_paise=int(r.total_paise),
        )
        for r in addon_rows
    ]

    # 3. By month (IST) & requested group_by series
    pay_ts = func.timezone("Asia/Kolkata", func.coalesce(Payment.captured_at, Payment.created_at))
    month_expr = func.to_char(pay_ts, "YYYY-MM")
    month_rows = (
        await db.execute(
            select(
                month_expr.label("period"),
                func.coalesce(func.sum(Payment.amount_paise), 0).label("gross_paise"),
                func.count().label("cnt"),
            )
            .select_from(Payment)
            .join(Booking, Booking.id == Payment.booking_id)
            .where(
                Payment.status.in_(_PAID_PAYMENT_STATUSES),
                func.coalesce(Payment.captured_at, Payment.created_at) >= from_dt,
                func.coalesce(Payment.captured_at, Payment.created_at) <= to_dt,
                *b_filters,
            )
            .group_by(month_expr)
            .order_by(month_expr.asc())
        )
    ).all()

    ref_ts = func.timezone("Asia/Kolkata", func.coalesce(Refund.processed_at, Refund.created_at))
    ref_month_expr = func.to_char(ref_ts, "YYYY-MM")
    ref_month_rows = (
        await db.execute(
            select(
                ref_month_expr.label("period"),
                func.coalesce(func.sum(Refund.amount_paise), 0).label("refunds_paise"),
            )
            .select_from(Refund)
            .join(Booking, Booking.id == Refund.booking_id)
            .where(
                Refund.status == RefundStatus.PROCESSED.value,
                func.coalesce(Refund.processed_at, Refund.created_at) >= from_dt,
                func.coalesce(Refund.processed_at, Refund.created_at) <= to_dt,
                *b_filters,
            )
            .group_by(ref_month_expr)
        )
    ).all()
    ref_month_map = {r.period: int(r.refunds_paise) for r in ref_month_rows}

    by_month = [
        RevenuePeriodRow(
            period=r.period,
            gross_paise=int(r.gross_paise),
            refunds_paise=ref_month_map.get(r.period, 0),
            net_paise=int(r.gross_paise) - ref_month_map.get(r.period, 0),
            payment_count=int(r.cnt),
        )
        for r in month_rows
    ]

    if group_by == ReportGroupBy.VENUE:
        series = [
            RevenuePeriodRow(
                period=v.venue_name,
                gross_paise=v.gross_paise,
                refunds_paise=v.refunds_paise,
                net_paise=v.net_paise,
                payment_count=v.booking_count,
            )
            for v in by_venue
        ]
    elif group_by == ReportGroupBy.MONTH:
        series = by_month
    else:
        fmt = "YYYY-MM-DD" if group_by == ReportGroupBy.DAY else "IYYY-\"W\"IW"
        grp_expr = func.to_char(pay_ts, fmt)
        grp_rows = (
            await db.execute(
                select(
                    grp_expr.label("period"),
                    func.coalesce(func.sum(Payment.amount_paise), 0).label("gross_paise"),
                    func.count().label("cnt"),
                )
                .select_from(Payment)
                .join(Booking, Booking.id == Payment.booking_id)
                .where(
                    Payment.status.in_(_PAID_PAYMENT_STATUSES),
                    func.coalesce(Payment.captured_at, Payment.created_at) >= from_dt,
                    func.coalesce(Payment.captured_at, Payment.created_at) <= to_dt,
                    *b_filters,
                )
                .group_by(grp_expr)
                .order_by(grp_expr.asc())
            )
        ).all()
        series = [
            RevenuePeriodRow(
                period=r.period,
                gross_paise=int(r.gross_paise),
                refunds_paise=0,
                net_paise=int(r.gross_paise),
                payment_count=int(r.cnt),
            )
            for r in grp_rows
        ]

    # Include refunds on venues that had no new captures in window
    if total_refunds == 0 and ref_by_venue:
        total_refunds = sum(ref_by_venue.values())

    return RevenueReportData(
        gross_paise=total_gross,
        refunds_paise=total_refunds,
        net_paise=total_gross - total_refunds,
        by_venue=by_venue,
        by_addon=by_addon,
        by_month=by_month,
        series=series,
    )


async def fetch_peak_hours_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> PeakHoursReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = [
        Booking.status.in_((*_ACTIVE_OCCUPANCY_STATUSES, *_PENDING_REQUEST_STATUSES)),
        Booking.starts_at >= from_dt,
        Booking.starts_at <= to_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]
    ist_start = func.timezone("Asia/Kolkata", Booking.starts_at)

    hr_expr = func.extract("hour", ist_start)
    hr_rows = (
        await db.execute(
            select(
                hr_expr.label("hr"),
                func.count().label("cnt"),
                func.coalesce(
                    func.sum(func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0),
                    0.0,
                ).label("hours"),
            )
            .where(*b_filters)
            .group_by(hr_expr)
            .order_by(hr_expr.asc())
        )
    ).all()
    by_hour = [
        PeakHourBucket(
            hour=int(r.hr),
            label=f"{int(r.hr):02d}:00",
            booking_count=int(r.cnt),
            booked_hours=round(float(r.hours), 2),
        )
        for r in hr_rows
    ]

    wd_expr = func.extract("isodow", ist_start)
    wd_rows = (
        await db.execute(
            select(
                wd_expr.label("wd"),
                func.count().label("cnt"),
                func.coalesce(
                    func.sum(func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0),
                    0.0,
                ).label("hours"),
            )
            .where(*b_filters)
            .group_by(wd_expr)
            .order_by(wd_expr.asc())
        )
    ).all()
    by_weekday = [
        PeakWeekdayBucket(
            weekday=(int(r.wd) - 1) % 7,
            label=_WEEKDAY_LABELS[(int(r.wd) - 1) % 7],
            booking_count=int(r.cnt),
            booked_hours=round(float(r.hours), 2),
        )
        for r in wd_rows
    ]

    top_hr = max(by_hour, key=lambda x: x.booking_count, default=None)
    top_wd = max(by_weekday, key=lambda x: x.booking_count, default=None)
    return PeakHoursReportData(
        peak_hour=top_hr.hour if top_hr else None,
        peak_hour_label=top_hr.label if top_hr else None,
        peak_weekday=top_wd.label if top_wd else None,
        by_hour=by_hour,
        by_weekday=by_weekday,
    )


async def fetch_approval_turnaround_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> ApprovalTurnaroundReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = _venue_filter_clause(Booking.venue_id, scoped_ids)

    turnaround_hours = (
        func.extract(
            "epoch",
            Approval.decided_at - func.coalesce(Booking.submitted_at, Booking.created_at),
        )
        / 3600.0
    )
    role_col = func.coalesce(Approval.role, Approval.required_role)

    rows = (
        await db.execute(
            select(
                role_col.label("role"),
                func.count().label("cnt"),
                func.percentile_cont(0.5).within_group(turnaround_hours).label("median_h"),
                func.percentile_cont(0.9).within_group(turnaround_hours).label("p90_h"),
                func.count().filter(turnaround_hours > 48.0).label("sla_breach"),
            )
            .select_from(Approval)
            .join(Booking, Booking.id == Approval.booking_id)
            .where(
                Approval.decided_at.is_not(None),
                Approval.decided_at >= from_dt,
                Approval.decided_at <= to_dt,
                *b_filters,
            )
            .group_by(role_col)
            .order_by(role_col.asc())
        )
    ).all()

    overall_row = (
        await db.execute(
            select(
                func.count().label("cnt"),
                func.percentile_cont(0.5).within_group(turnaround_hours).label("median_h"),
                func.percentile_cont(0.9).within_group(turnaround_hours).label("p90_h"),
            )
            .select_from(Approval)
            .join(Booking, Booking.id == Approval.booking_id)
            .where(
                Approval.decided_at.is_not(None),
                Approval.decided_at >= from_dt,
                Approval.decided_at <= to_dt,
                *b_filters,
            )
        )
    ).one()

    by_role = [
        TurnaroundByRoleRow(
            role=str(r.role),
            decided_count=int(r.cnt),
            median_hours=round(max(0.0, float(r.median_h or 0.0)), 2),
            p90_hours=round(max(0.0, float(r.p90_h or 0.0)), 2),
            sla_breach_count=int(r.sla_breach or 0),
        )
        for r in rows
    ]

    return ApprovalTurnaroundReportData(
        total_decided=int(overall_row.cnt or 0),
        overall_median_hours=round(max(0.0, float(overall_row.median_h or 0.0)), 2),
        overall_p90_hours=round(max(0.0, float(overall_row.p90_h or 0.0)), 2),
        by_role=by_role,
    )


async def fetch_internal_vs_external_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> InternalVsExternalReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = [
        Booking.status != BookingStatus.DRAFT.value,
        Booking.starts_at >= from_dt,
        Booking.starts_at <= to_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]

    pay_subq = (
        select(
            Payment.booking_id,
            func.coalesce(func.sum(Payment.amount_paise), 0).label("paid_paise"),
        )
        .where(Payment.status.in_(_PAID_PAYMENT_STATUSES))
        .group_by(Payment.booking_id)
        .subquery()
    )

    seg_expr = case(
        (Booking.is_internal.is_(True), "internal"),
        else_=Booking.renter_type,
    )
    rows = (
        await db.execute(
            select(
                seg_expr.label("segment"),
                func.count(Booking.id).label("cnt"),
                func.coalesce(
                    func.sum(func.extract("epoch", Booking.ends_at - Booking.starts_at) / 3600.0),
                    0.0,
                ).label("hours"),
                func.coalesce(func.sum(pay_subq.c.paid_paise), 0).label("revenue_paise"),
            )
            .select_from(Booking)
            .outerjoin(pay_subq, pay_subq.c.booking_id == Booking.id)
            .where(*b_filters)
            .group_by(seg_expr)
            .order_by(func.count(Booking.id).desc())
        )
    ).all()

    total_bookings = sum(int(r.cnt) for r in rows)
    segments = [
        RenterSegmentRow(
            segment=str(r.segment),
            booking_count=int(r.cnt),
            booked_hours=round(float(r.hours), 2),
            revenue_paise=int(r.revenue_paise),
            share_percent=round((int(r.cnt) / total_bookings) * 100.0, 1) if total_bookings else 0.0,
        )
        for r in rows
    ]
    return InternalVsExternalReportData(total_bookings=total_bookings, segments=segments)


async def fetch_top_renters_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> TopRentersReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = [
        Booking.status != BookingStatus.DRAFT.value,
        Booking.starts_at >= from_dt,
        Booking.starts_at <= to_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]

    pay_subq = (
        select(
            Payment.booking_id,
            func.coalesce(func.sum(Payment.amount_paise), 0).label("paid_paise"),
        )
        .where(Payment.status.in_(_PAID_PAYMENT_STATUSES))
        .group_by(Payment.booking_id)
        .subquery()
    )

    rows = (
        await db.execute(
            select(
                User.id.label("user_id"),
                User.name.label("name"),
                Profile.organisation.label("organisation"),
                User.renter_type.label("renter_type"),
                func.count(Booking.id).label("booking_count"),
                func.count().filter(Booking.status == BookingStatus.CANCELLED.value).label("cancelled_count"),
                func.coalesce(func.sum(func.coalesce(pay_subq.c.paid_paise, Booking.total_paise)), 0).label(
                    "total_paise"
                ),
            )
            .select_from(Booking)
            .join(User, User.id == Booking.user_id)
            .outerjoin(Profile, Profile.user_id == User.id)
            .outerjoin(pay_subq, pay_subq.c.booking_id == Booking.id)
            .where(*b_filters)
            .group_by(User.id, User.name, Profile.organisation, User.renter_type)
            .order_by(
                func.coalesce(func.sum(func.coalesce(pay_subq.c.paid_paise, Booking.total_paise)), 0).desc(),
                func.count(Booking.id).desc(),
            )
            .limit(20)
        )
    ).all()

    return TopRentersReportData(
        renters=[
            TopRenterRow(
                user_id=r.user_id,
                name=r.name,
                organisation=r.organisation,
                renter_type=r.renter_type,
                booking_count=int(r.booking_count),
                cancelled_count=int(r.cancelled_count),
                total_paise=int(r.total_paise),
            )
            for r in rows
        ]
    )


async def fetch_cancellations_and_refunds_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> CancellationsAndRefundsReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = [
        Booking.status != BookingStatus.DRAFT.value,
        Booking.created_at >= from_dt,
        Booking.created_at <= to_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]

    counts_row = (
        await db.execute(
            select(
                func.count().label("total"),
                func.count().filter(Booking.status == BookingStatus.CANCELLED.value).label("cancelled"),
            ).where(*b_filters)
        )
    ).one()
    total_bookings = int(counts_row.total or 0)
    cancelled_count = int(counts_row.cancelled or 0)
    rate = round((cancelled_count / total_bookings) * 100.0, 1) if total_bookings else 0.0

    reason_rows = (
        await db.execute(
            select(
                Booking.cancellation_reason.label("reason"),
                func.count().label("cnt"),
            )
            .where(Booking.status == BookingStatus.CANCELLED.value, *b_filters)
            .group_by(Booking.cancellation_reason)
            .order_by(func.count().desc())
            .limit(10)
        )
    ).all()

    refund_rows = (
        await db.execute(
            select(
                Refund.status,
                func.count().label("cnt"),
                func.coalesce(func.sum(Refund.amount_paise), 0).label("amt"),
            )
            .select_from(Refund)
            .join(Booking, Booking.id == Refund.booking_id)
            .where(
                Refund.created_at >= from_dt,
                Refund.created_at <= to_dt,
                *_venue_filter_clause(Booking.venue_id, scoped_ids),
            )
            .group_by(Refund.status)
        )
    ).all()

    refunds_by_status = [
        CancellationStatusCount(status=r.status, count=int(r.cnt), amount_paise=int(r.amt))
        for r in refund_rows
    ]
    total_refunded = sum(
        r.amount_paise for r in refunds_by_status if r.status == RefundStatus.PROCESSED.value
    )

    return CancellationsAndRefundsReportData(
        total_bookings=total_bookings,
        cancelled_count=cancelled_count,
        cancellation_rate_percent=rate,
        total_refunded_paise=total_refunded,
        refunds_by_status=refunds_by_status,
        top_reasons=[{"reason": r.reason or "Not specified", "count": int(r.cnt)} for r in reason_rows],
    )


async def fetch_deposits_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
    release_after_hours: int = 72,
) -> DepositsReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    now_utc = utc_now()
    b_filters = [
        Deposit.created_at >= from_dt,
        Deposit.created_at <= to_dt,
        *_venue_filter_clause(Booking.venue_id, scoped_ids),
    ]

    summary_row = (
        await db.execute(
            select(
                func.coalesce(
                    func.sum(
                        case((Deposit.status == DepositStatus.HELD.value, Deposit.amount_paise), else_=0)
                    ),
                    0,
                ).label("held_paise"),
                func.coalesce(func.sum(Deposit.released_amount_paise), 0).label("released_paise"),
                func.count().filter(Deposit.status == DepositStatus.HELD.value).label("held_count"),
                func.coalesce(
                    func.sum(
                        case(
                            (
                                Deposit.status.in_(
                                    (DepositStatus.PARTIALLY_RELEASED.value, DepositStatus.FORFEITED.value)
                                ),
                                Deposit.amount_paise - Deposit.released_amount_paise,
                            ),
                            else_=0,
                        )
                    ),
                    0,
                ).label("deducted_paise"),
            )
            .select_from(Deposit)
            .join(Booking, Booking.id == Deposit.booking_id)
            .where(*b_filters)
        )
    ).one()

    held_rows = (
        await db.execute(
            select(
                Deposit,
                Booking.reference.label("booking_ref"),
                Booking.ends_at.label("ends_at"),
                Venue.name.label("venue_name"),
                User.name.label("renter_name"),
            )
            .select_from(Deposit)
            .join(Booking, Booking.id == Deposit.booking_id)
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .where(*b_filters)
            .order_by(Booking.ends_at.asc())
            .limit(50)
        )
    ).all()

    items: list[DepositItemRow] = []
    eligible_count = 0
    for dep, b_ref, ends_at, v_name, r_name in held_rows:
        eligible_at = ensure_utc(ends_at) + timedelta(hours=release_after_hours)
        is_eligible = dep.status == DepositStatus.HELD.value and now_utc >= eligible_at
        if is_eligible:
            eligible_count += 1
        items.append(
            DepositItemRow(
                deposit_id=dep.id,
                booking_id=dep.booking_id,
                booking_reference=b_ref,
                venue_name=v_name,
                renter_name=r_name,
                amount_paise=int(dep.amount_paise),
                released_amount_paise=int(dep.released_amount_paise),
                status=dep.status,
                event_ends_at=ends_at,
                eligible_at=eligible_at,
                is_eligible_for_release=is_eligible,
            )
        )

    return DepositsReportData(
        held_paise=int(summary_row.held_paise),
        released_paise=int(summary_row.released_paise),
        deducted_paise=int(summary_row.deducted_paise),
        held_count=int(summary_row.held_count),
        eligible_for_release_count=eligible_count,
        items=items,
    )


async def fetch_executive_summary_report(
    db: AsyncSession,
    *,
    from_dt: datetime,
    to_dt: datetime,
    venue_id: uuid.UUID | None,
    allowed_venue_ids: list[uuid.UUID] | None,
) -> ExecutiveSummaryReportData:
    scoped_ids = _effective_venue_ids(venue_id, allowed_venue_ids)
    b_filters = _venue_filter_clause(Booking.venue_id, scoped_ids)

    counts_row = (
        await db.execute(
            select(
                func.count().filter(Booking.status != BookingStatus.DRAFT.value).label("total_bookings"),
                func.count()
                .filter(
                    Booking.status.in_(
                        (BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value)
                    )
                )
                .label("confirmed_bookings"),
                func.count()
                .filter(
                    Booking.status.in_(_PENDING_REQUEST_STATUSES),
                    Booking.needs_principal.is_(True),
                )
                .label("pending_principal"),
            ).where(
                Booking.created_at >= from_dt,
                Booking.created_at <= to_dt,
                *b_filters,
            )
        )
    ).one()

    rev = await fetch_revenue_report(
        db,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue_id,
        allowed_venue_ids=allowed_venue_ids,
        group_by=ReportGroupBy.MONTH,
    )
    util = await fetch_utilisation_report(
        db,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue_id,
        allowed_venue_ids=allowed_venue_ids,
    )
    turnaround = await fetch_approval_turnaround_report(
        db,
        from_dt=from_dt,
        to_dt=to_dt,
        venue_id=venue_id,
        allowed_venue_ids=allowed_venue_ids,
    )

    numbers = ExecutiveHeadlineNumbers(
        total_bookings=int(counts_row.total_bookings or 0),
        confirmed_bookings=int(counts_row.confirmed_bookings or 0),
        net_revenue_paise=rev.net_paise,
        utilisation_percent=util.overall_utilisation_percent,
        pending_principal_approvals=int(counts_row.pending_principal or 0),
        median_turnaround_hours=turnaround.overall_median_hours,
    )

    from_label = to_ist(from_dt).strftime("%d %b %Y")
    to_label = to_ist(to_dt).strftime("%d %b %Y")
    top_venue_note = (
        f" {rev.by_venue[0].venue_name} led revenue at {format_inr(rev.by_venue[0].net_paise)}."
        if rev.by_venue
        else ""
    )
    summary_paragraph = (
        f"Between {from_label} and {to_label}, SJB Venue Hub recorded {numbers.total_bookings} booking "
        f"requests with {numbers.confirmed_bookings} confirmed events and net revenue of "
        f"{format_inr(numbers.net_revenue_paise)}. Overall venue utilisation stood at "
        f"{numbers.utilisation_percent:.1f}% with a median approval turnaround of "
        f"{numbers.median_turnaround_hours:.1f} hours; {numbers.pending_principal_approvals} request(s) "
        f"currently await Principal review.{top_venue_note}"
    )

    return ExecutiveSummaryReportData(
        summary_paragraph=summary_paragraph,
        numbers=numbers,
    )


# Explicit imports kept for mypy type verification
_ = (UTC, defaultdict, literal)
