"""Tests for escalation engine (every field, operator, priority order, tester, and CRUD)."""

import uuid
from datetime import UTC, datetime

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.enums import (
    EscalationField,
    EscalationMatchMode,
    EscalationOperator,
    RenterType,
)
from app.modules.approvals.escalation import (
    EscalationContext,
    EscalationRuleSpec,
    build_escalation_context,
    evaluate_condition,
    evaluate_escalation_rules,
    summarize_rule,
)
from tests.conftest import FakeAdapterBundle
from tests.unit.bookings.harness import (
    build_a03_test_app,
    future_ist_slot,
    login_renter,
    login_staff,
    open_a03_client,
    seed_venue_with_rates,
)


def test_escalation_every_field_and_operator() -> None:
    """Cover every EscalationField and EscalationOperator deterministically."""
    venue_id = str(uuid.uuid4())
    other_venue = str(uuid.uuid4())
    ctx = EscalationContext(
        venue_id=venue_id,
        venue_name="Main Auditorium",
        venue_tags=("auditorium", "main_auditorium"),
        renter_type=RenterType.EXTERNAL_ORGANISATION.value,
        attendees=650,
        duration_hours=10.5,
        duration_days=4.0,
        total_paise=12_500_000,
        addons_total_paise=250_000,
        days_ahead=2.5,
        is_weekend=True,
        event_type="conference",
    )

    cases = [
        ({"field": EscalationField.VENUE_ID.value, "op": EscalationOperator.EQ.value, "value": venue_id}, True),
        ({"field": EscalationField.VENUE_ID.value, "op": EscalationOperator.NEQ.value, "value": other_venue}, True),
        ({"field": EscalationField.VENUE_TAG.value, "op": EscalationOperator.IN.value, "value": ["main_auditorium"]}, True),
        ({"field": EscalationField.VENUE_TAG.value, "op": EscalationOperator.NOT_IN.value, "value": ["classroom"]}, True),
        ({"field": EscalationField.VENUE_TAG.value, "op": EscalationOperator.EQ.value, "value": "auditorium"}, True),
        ({"field": EscalationField.VENUE_TAG.value, "op": EscalationOperator.NEQ.value, "value": "sports"}, True),
        ({"field": EscalationField.RENTER_TYPE.value, "op": EscalationOperator.EQ.value, "value": "external_organisation"}, True),
        ({"field": EscalationField.ATTENDEES.value, "op": EscalationOperator.GT.value, "value": 500}, True),
        ({"field": EscalationField.ATTENDEES.value, "op": EscalationOperator.GTE.value, "value": 650}, True),
        ({"field": EscalationField.ATTENDEES.value, "op": EscalationOperator.BETWEEN.value, "value": [600, 700]}, True),
        ({"field": EscalationField.DURATION_HOURS.value, "op": EscalationOperator.GTE.value, "value": 10.5}, True),
        ({"field": EscalationField.DURATION_DAYS.value, "op": EscalationOperator.GT.value, "value": 3}, True),
        ({"field": EscalationField.TOTAL_PAISE.value, "op": EscalationOperator.GT.value, "value": 10_000_000}, True),
        ({"field": EscalationField.ADDONS_TOTAL_PAISE.value, "op": EscalationOperator.GT.value, "value": 0}, True),
        ({"field": EscalationField.DAYS_AHEAD.value, "op": EscalationOperator.LT.value, "value": 3}, True),
        ({"field": EscalationField.DAYS_AHEAD.value, "op": EscalationOperator.LTE.value, "value": 2.5}, True),
        ({"field": EscalationField.IS_WEEKEND.value, "op": EscalationOperator.EQ.value, "value": True}, True),
        ({"field": EscalationField.EVENT_TYPE.value, "op": EscalationOperator.IN.value, "value": ["conference", "expo"]}, True),
        ({"field": EscalationField.EVENT_TYPE.value, "op": EscalationOperator.NOT_IN.value, "value": ["exam"]}, True),
        ({"field": EscalationField.ATTENDEES.value, "op": EscalationOperator.LT.value, "value": 100}, False),
    ]
    for cond, expected in cases:
        matched, _desc = evaluate_condition(cond, ctx)
        assert matched is expected, cond


def test_escalation_priority_ordering_match_modes_and_plain_summary() -> None:
    forced_low = uuid.uuid4()
    forced_high = uuid.uuid4()

    # Saturday in IST (2026-12-12 04:00Z == 09:30 IST Saturday)
    sat_start = datetime(2026, 12, 12, 4, 0, tzinfo=UTC)
    sat_end = datetime(2026, 12, 12, 10, 0, tzinfo=UTC)
    ctx = build_escalation_context(
        venue_name="Main Auditorium",
        venue_tags=["main_auditorium"],
        renter_type=RenterType.EXTERNAL_ORGANISATION.value,
        attendees=600,
        starts_at=sat_start,
        ends_at=sat_end,
        total_paise=4_000_000,
        now=datetime(2026, 12, 10, 4, 0, tzinfo=UTC),
    )
    assert ctx.is_weekend is True
    assert ctx.duration_hours == 6.0

    rules = [
        EscalationRuleSpec(
            id="r-low-prio",
            name="Attendance over 500",
            match=EscalationMatchMode.ALL.value,
            conditions=({"field": "attendees", "op": "gt", "value": 500},),
            effect={"requires_role": "principal", "block_admin_only": True, "force_policy_id": str(forced_low)},
            priority=50,
            is_active=True,
        ),
        EscalationRuleSpec(
            id="r-high-prio",
            name="Weekend OR Auditorium",
            match=EscalationMatchMode.ANY.value,
            conditions=(
                {"field": "venue_tag", "op": "in", "value": ["main_auditorium"]},
                {"field": "attendees", "op": "gt", "value": 5000},
            ),
            effect={"requires_role": "principal", "block_admin_only": True, "force_policy_id": str(forced_high)},
            priority=10,
            is_active=True,
        ),
        EscalationRuleSpec(
            id="r-inactive",
            name="Inactive rule",
            match=EscalationMatchMode.ALL.value,
            conditions=({"field": "attendees", "op": "gt", "value": 1},),
            effect={"requires_role": "principal", "block_admin_only": True},
            priority=1,
            is_active=False,
        ),
    ]

    result = evaluate_escalation_rules(
        rules,
        ctx,
        policy_names_by_id={forced_high: "Principal only", forced_low: "Admin then Principal"},
    )
    assert result.needs_principal is True
    assert result.block_admin_only is True
    assert result.forced_policy_id == forced_high
    assert [m.rule_id for m in result.matches] == ["r-high-prio", "r-low-prio"]
    assert "Main Auditorium" in result.plain_language_outcome
    assert "Attendance above 500" in result.plain_language_outcome

    summary = summarize_rule(
        name="Test rule",
        match="all",
        conditions=[{"field": "attendees", "op": "gt", "value": 500}],
        effect={"requires_role": "principal", "block_admin_only": True},
    )
    assert "Attendance above 500" in summary
    assert "Requires Principal" in summary


async def test_escalation_rules_crud_tester_and_snapshot_isolation(
    seeded_db: AsyncSession,
    redis_client,
    test_settings,
    fake_adapters: FakeAdapterBundle,
) -> None:
    app = build_a03_test_app(
        test_settings=test_settings,
        db_session=seeded_db,
        redis_client=redis_client,
        fake_adapters=fake_adapters,
    )
    venue = await seed_venue_with_rates(
        seeded_db,
        slug="auditorium-esc",
        name="Main Auditorium",
        capacity=1000,
        tags=["main_auditorium"],
    )
    small_hall = await seed_venue_with_rates(
        seeded_db,
        slug="small-hall-esc",
        name="CSC Seminar Hall",
        capacity=120,
        tags=["seminar"],
    )
    await seeded_db.commit()

    async with await open_a03_client(app) as client:
        super_tok = await login_staff(client, "super@sjbit.edu.in", "SjbSuper@2026!")
        renter_tok = await login_renter(client)

        # List seeded rules
        rules_resp = await client.get(
            "/api/v1/admin/escalation-rules",
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert rules_resp.status_code == 200
        assert len(rules_resp.json()) >= 4
        assert all("summary" in r and r["summary"] for r in rules_resp.json())

        # Create custom escalation rule for weekend + attendees >= 80
        create_resp = await client.post(
            "/api/v1/admin/escalation-rules",
            json={
                "name": "Medium crowd concert check",
                "match": "all",
                "conditions": [
                    {"field": "event_type", "op": "eq", "value": "concert"},
                    {"field": "attendees", "op": "gte", "value": 80},
                ],
                "effect": {"requires_role": "principal", "block_admin_only": True},
                "priority": 15,
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert create_resp.status_code == 201, create_resp.text
        custom_rule = create_resp.json()

        # Run rule tester for Main Auditorium + 600 attendees
        test_resp = await client.post(
            "/api/v1/admin/escalation-rules/test",
            json={
                "venue_id": str(venue.id),
                "attendees": 600,
                "renter_type": "external_organisation",
                "total_paise": 5_000_000,
            },
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert test_resp.status_code == 200
        test_json = test_resp.json()
        assert test_json["needs_principal"] is True
        assert test_json["block_admin_only"] is True
        assert "This request would need the Principal because:" in test_json["plain_language_outcome"]

        # Submit a booking on small_hall matching the custom rule (snapshot stored)
        s_at, e_at = future_ist_slot(days_ahead=6, start_hour_ist=10, duration_hours=3)
        bk_resp = await client.post(
            "/api/v1/bookings",
            json={
                "venue_id": str(small_hall.id),
                "starts_at": s_at.isoformat(),
                "ends_at": e_at.isoformat(),
                "attendees": 90,
                "event_details": {"title": "Acoustic Night", "event_type": "concert"},
            },
            headers={"Authorization": f"Bearer {renter_tok}", "Idempotency-Key": "esc-snap-1"},
        )
        assert bk_resp.status_code == 201, bk_resp.text
        booking_id = bk_resp.json()["id"]

        # Delete custom rule afterwards: existing booking keeps its snapshot & needs_principal=True
        del_resp = await client.delete(
            f"/api/v1/admin/escalation-rules/{custom_rule['id']}",
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert del_resp.status_code == 204

        staff_detail = await client.get(
            f"/api/v1/staff/bookings/{booking_id}",
            headers={"Authorization": f"Bearer {super_tok}"},
        )
        assert staff_detail.status_code == 200
        assert staff_detail.json()["needs_principal"] is True
        assert len(staff_detail.json()["escalation_matches"]) >= 1
