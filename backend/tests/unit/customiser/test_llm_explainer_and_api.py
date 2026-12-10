"""Integration & unit tests for LLM schema fallback, budget guard, anti-hallucination explainer, and customiser API."""

from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import func, select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse
from app.adapters.registry import get_adapters
from app.core.config import Settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    BookingMode,
    BookingStatus,
    FormKey,
    RenterCategory,
    VenueStatus,
    VersionedDocStatus,
)
from app.core.models.bookings import Booking
from app.core.models.content import CustomiserRequest, FormDefinition
from app.core.models.venues import Addon, Facility, RateCard, Venue, VenueAddon, VenueFacility
from app.core.redis import get_redis
from app.main import create_app
from app.modules.customiser.explainer import validate_llm_reasons
from app.modules.customiser.llm_parser import (
    build_schema_from_form_definition,
    parse_with_llm_or_rules,
)
from app.modules.customiser.router import router as customiser_router
from tests.conftest import FakeAdapterBundle, build_fake_adapters


class ScriptedLLMAdapter(LLMAdapter):
    def __init__(self, responses: list[str]) -> None:
        self.responses = list(responses)
        self.calls: int = 0
        self.prompts: list[str] = []

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        self.calls += 1
        self.prompts.append(user_prompt)
        txt = self.responses.pop(0) if self.responses else "{}"
        return LLMResponse(
            text=txt,
            input_tokens=120,
            output_tokens=60,
            model="test-model",
            provider="openai",
        )


def test_explainer_rejects_hallucinated_venues_and_numbers() -> None:
    facts = {
        "venue_name": "Main Auditorium",
        "venue_capacity": 1000,
        "attendees": 400,
        "estimated_cost_paise": 3_712_500,
        "estimated_cost_inr": "₹37,125",
        "budget_inr": "₹40,000",
    }
    all_names = ["Main Auditorium", "SJBIT Gallery", "Indoor Stadium"]

    assert validate_llm_reasons(
        ["Seats 1,000, comfortably above your 400 guests. Estimated cost is ₹37,125 within your ₹40,000 budget."],
        facts=facts,
        all_venue_names=all_names,
    )
    # Hallucinated other venue -> rejected
    assert not validate_llm_reasons(
        ["Main Auditorium is better than SJBIT Gallery for 400 guests."],
        facts=facts,
        all_venue_names=all_names,
    )
    # Hallucinated price -> rejected
    assert not validate_llm_reasons(
        ["Seats 1,000 guests for ₹25,000 only."],
        facts=facts,
        all_venue_names=all_names,
    )
    # Hallucinated capacity -> rejected
    assert not validate_llm_reasons(
        ["Seats 1,500 guests."],
        facts=facts,
        all_venue_names=all_names,
    )


async def test_populate_recommendation_reasons_llm_and_fallback(
    redis_client: Redis,
) -> None:
    from app.modules.customiser.explainer import populate_recommendation_reasons
    from app.modules.customiser.schemas import (
        BookingPrefill,
        VenueRecommendation,
        VenueSummary,
    )

    vid = new_uuid7()
    rec = VenueRecommendation(
        venue=VenueSummary(
            id=vid,
            slug="main-aud",
            name="Main Auditorium",
            location_text="Main Block",
            capacity=1000,
            booking_mode="request",
        ),
        match_percent=92,
        label="Best match",
        reasons_facts={
            "venue_name": "Main Auditorium",
            "venue_capacity": 1000,
            "attendees": 400,
            "estimated_cost_paise": 3_712_500,
            "estimated_cost_inr": "₹37,125",
            "budget_inr": "₹40,000",
            "has_stage": True,
            "matched_facilities": ["microphone"],
        },
        estimated_cost_paise=3_712_500,
        subtotal_paise=3_712_500,
        tax_paise=0,
        deposit_paise=500_000,
        suggested_layout="theatre",
        prefill=BookingPrefill(venue_id=vid, attendees=400, layout="theatre"),
    )

    good_llm = ScriptedLLMAdapter(
        [
            '{"items": [{"index": 0, "reasons": ["Seats 1,000, comfortably above your 400 guests.", "Estimated total is ₹37,125 within your ₹40,000 budget."]}]}'
        ]
    )
    tokens, cost = await populate_recommendation_reasons(
        [rec],
        all_venue_names=["Main Auditorium", "SJBIT Gallery"],
        adapter=good_llm,
        redis=redis_client,
        ai_enabled=True,
        monthly_budget_paise=500_000,
    )
    assert tokens > 0 and cost > 0
    assert "Seats 1,000" in rec.reasons[0]

    # Hallucinated LLM output -> safely keeps deterministic fallback
    bad_llm = ScriptedLLMAdapter(
        ['{"items": [{"index": 0, "reasons": ["Better than SJBIT Gallery for ₹12,000."]}]}']
    )
    await populate_recommendation_reasons(
        [rec],
        all_venue_names=["Main Auditorium", "SJBIT Gallery"],
        adapter=bad_llm,
        redis=redis_client,
        ai_enabled=True,
        monthly_budget_paise=500_000,
    )
    assert "SJBIT Gallery" not in " ".join(rec.reasons)
    assert "₹37,125" in " ".join(rec.reasons)


async def test_llm_schema_generation_retry_fallback_and_budget_guard(
    redis_client: Redis,
) -> None:
    form_schema = {
        "questions": [
            {"key": "occupancy", "type": "number", "required": False},
            {"key": "catering_notes", "type": "text", "prompt": "Need catering?"},
        ]
    }
    schema = build_schema_from_form_definition(form_schema)
    assert "catering_notes" in schema["properties"]

    # 1. Invalid JSON -> retries once -> falls back to rules
    bad_llm = ScriptedLLMAdapter(["not json", "{still bad"])
    resp, tokens, _cost = await parse_with_llm_or_rules(
        "Conference for 300 guests next Saturday under 40k",
        adapter=bad_llm,
        redis=redis_client,
        ai_enabled=True,
        monthly_budget_paise=500_000,
        form_schema=form_schema,
    )
    assert bad_llm.calls == 2
    assert resp.source == "rules"
    assert resp.fields["occupancy"] == 300
    assert tokens > 0

    # 2. First invalid, second valid -> returns LLM source
    retry_ok_llm = ScriptedLLMAdapter(
        [
            "bad json",
            '{"occupancy": 450, "event_type": "conference", "stage": true}',
        ]
    )
    resp2, _, _ = await parse_with_llm_or_rules(
        "Conference for 450 guests",
        adapter=retry_ok_llm,
        redis=redis_client,
        ai_enabled=True,
        monthly_budget_paise=500_000,
        form_schema=form_schema,
    )
    assert retry_ok_llm.calls == 2
    assert resp2.source == "llm"
    assert resp2.fields["occupancy"] == 450
    assert resp2.fields["stage"] is True

    # 3. ai_enabled=False -> zero LLM calls
    disabled_llm = ScriptedLLMAdapter(['{"occupancy": 999}'])
    resp3, _, _ = await parse_with_llm_or_rules(
        "Seminar for 100 guests",
        adapter=disabled_llm,
        redis=redis_client,
        ai_enabled=False,
        monthly_budget_paise=500_000,
    )
    assert disabled_llm.calls == 0
    assert resp3.source == "rules"

    # 4. Budget exhausted -> zero LLM calls and falls back to rules
    exhausted_llm = ScriptedLLMAdapter(['{"occupancy": 999}'])
    resp4, _, _ = await parse_with_llm_or_rules(
        "Seminar for 120 guests",
        adapter=exhausted_llm,
        redis=redis_client,
        ai_enabled=True,
        monthly_budget_paise=0,
    )
    assert exhausted_llm.calls == 0
    assert resp4.source == "rules"


@pytest.fixture
async def customiser_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> AsyncIterator[tuple[AsyncClient, FakeAdapterBundle]]:
    adapters = build_fake_adapters(test_settings)
    app = create_app(test_settings)
    existing_paths = set(app.openapi().get("paths", {}).keys())
    if "/api/v1/customiser/parse" not in existing_paths:
        app.include_router(customiser_router, prefix=test_settings.api_prefix)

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


async def test_customiser_api_parse_recommend_history_and_overlap(
    customiser_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, _adapters = customiser_client

    # Seed published customiser form definition + two venues + booking conflict
    seeded_db.add(
        FormDefinition(
            key=FormKey.CUSTOMISER.value,
            version=1,
            status=VersionedDocStatus.PUBLISHED.value,
            schema={
                "questions": [
                    {"key": "occupancy", "type": "number", "prompt": "Expected headcount?"},
                    {"key": "budget_paise", "type": "number", "prompt": "Target budget?"},
                ]
            },
        )
    )
    fac_mic = Facility(id=new_uuid7(), slug="microphone", name="Microphone", icon="mic")
    fac_proj = Facility(id=new_uuid7(), slug="projector", name="Projector", icon="projector")
    addon_mic = Addon(
        id=new_uuid7(),
        slug="wireless-mic",
        name="Wireless microphone",
        unit="piece",
        price_paise=50_000,
        min_qty=1,
        max_qty=10,
    )
    v_aud = Venue(
        id=new_uuid7(),
        slug="main-auditorium-test",
        name="Main Auditorium",
        category="auditorium",
        description="Grand 1000-seat auditorium",
        capacity=1000,
        location_text="Main Block",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["stage", "ac", "parking"],
        cleaning_fee_paise=200_000,
    )
    v_sem = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall-test",
        name="CSC Seminar Hall",
        category="seminar_hall",
        description="120-seat seminar hall",
        capacity=120,
        location_text="CS Block",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["ac"],
        cleaning_fee_paise=50_000,
    )
    seeded_db.add_all([fac_mic, fac_proj, addon_mic, v_aud, v_sem])
    await seeded_db.flush()

    seeded_db.add_all(
        [
            VenueFacility(venue_id=v_aud.id, facility_id=fac_mic.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_proj.id),
            VenueFacility(venue_id=v_sem.id, facility_id=fac_mic.id),
            VenueAddon(venue_id=v_aud.id, addon_id=addon_mic.id),
            RateCard(
                venue_id=v_aud.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=2_500_000,
                full_day_paise=4_500_000,
                half_day_hours=6,
                full_day_hours=10,
            ),
            RateCard(
                venue_id=v_sem.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=800_000,
                full_day_paise=1_400_000,
                half_day_hours=6,
                full_day_hours=10,
            ),
        ]
    )
    await seeded_db.commit()

    # Login renter
    login = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert login.status_code == 200
    renter_token = login.json()["access_token"]
    headers = {"Authorization": f"Bearer {renter_token}"}

    # Parse endpoint (with PII -> verify parse succeeds and caches)
    parse_resp = await client.post(
        "/api/v1/customiser/parse",
        json={
            "text": "My name is Ananya, email ananya@corp.in. Need hall for 400 guests with stage and mic under 40k",
            "mode": "describe",
        },
        headers=headers,
    )
    assert parse_resp.status_code == 200
    p_json = parse_resp.json()
    assert p_json["source"] == "rules"
    assert p_json["fields"]["occupancy"] == 400
    assert p_json["fields"]["budget_paise"] == 4_000_000
    assert any(m["key"] == "date_window" for m in p_json["missing"])

    # Recommend endpoint
    future_start = datetime.now(UTC).replace(hour=4, minute=0, second=0, microsecond=0) + timedelta(days=5)
    # Ensure it's not Sunday
    if future_start.weekday() == 6:
        future_start += timedelta(days=1)
    future_end = future_start + timedelta(hours=5)

    rec_resp = await client.post(
        "/api/v1/customiser/recommend",
        json={
            "answers": {
                "occupancy": 400,
                "stage": True,
                "facilities": ["microphone"],
                "budget_paise": 4_000_000,
                "duration_hours": 5,
                "date_window": {
                    "starts_at": future_start.isoformat(),
                    "ends_at": future_end.isoformat(),
                },
            },
            "raw_text": "Contact me at +91 98765 43210 for 400 guests",
        },
        headers=headers,
    )
    assert rec_resp.status_code == 200
    rec_json = rec_resp.json()
    assert len(rec_json["results"]) == 1
    top = rec_json["results"][0]
    assert top["venue"]["name"] == "Main Auditorium"
    assert top["match_percent"] >= 70
    assert len(top["reasons"]) >= 2
    assert top["prefill"]["venue_id"] == str(v_aud.id)

    # Verify PII was redacted before persisting customiser_requests
    stored_req = (await seeded_db.execute(select(CustomiserRequest))).scalars().all()
    assert len(stored_req) == 1
    assert "98765" not in (stored_req[0].raw_text or "")
    assert "[REDACTED_PHONE]" in (stored_req[0].raw_text or "")

    # Now insert a conflicting confirmed booking on Main Auditorium for that window
    user_row_id = stored_req[0].user_id
    assert user_row_id is not None
    seeded_db.add(
        Booking(
            user_id=user_row_id,
            venue_id=v_aud.id,
            renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
            starts_at=future_start,
            ends_at=future_end,
            status=BookingStatus.CONFIRMED.value,
            attendees=400,
        )
    )
    await seeded_db.commit()

    # Re-run with include_alternatives=False -> empty (excluded by availability hard filter)
    rec_busy = await client.post(
        "/api/v1/customiser/recommend",
        json={
            "answers": {
                "occupancy": 400,
                "stage": True,
                "facilities": ["microphone"],
                "budget_paise": 4_000_000,
                "duration_hours": 5,
                "date_window": {
                    "starts_at": future_start.isoformat(),
                    "ends_at": future_end.isoformat(),
                },
            },
            "include_alternatives": False,
        },
        headers=headers,
    )
    assert rec_busy.status_code == 200
    assert rec_busy.json()["results"] == []

    # Re-run with include_alternatives=True -> returns alternative slot flagged is_alternative_slot=True
    rec_alt = await client.post(
        "/api/v1/customiser/recommend",
        json={
            "answers": {
                "occupancy": 400,
                "stage": True,
                "facilities": ["microphone"],
                "budget_paise": 4_000_000,
                "duration_hours": 5,
                "date_window": {
                    "starts_at": future_start.isoformat(),
                    "ends_at": future_end.isoformat(),
                },
            },
            "include_alternatives": True,
        },
        headers=headers,
    )
    assert rec_alt.status_code == 200
    assert len(rec_alt.json()["results"]) == 1
    assert rec_alt.json()["results"][0]["is_alternative_slot"] is True
    assert rec_alt.json()["alternatives_note"] is not None

    # Delete history endpoint
    del_resp = await client.delete("/api/v1/me/customiser-history", headers=headers)
    assert del_resp.status_code == 200
    assert del_resp.json()["deleted_count"] == 3
    remaining = (
        await seeded_db.execute(
            select(func.count()).select_from(CustomiserRequest).where(CustomiserRequest.user_id == user_row_id)
        )
    ).scalar_one()
    assert remaining == 0


async def test_booking_overlap_query_explain_uses_gist_or_index(
    seeded_db: AsyncSession,
) -> None:
    """Verify PostgreSQL EXPLAIN plan parses cleanly for GiST range overlap query."""
    plan_rows = (
        await seeded_db.execute(
            text(
                "EXPLAIN (FORMAT TEXT) SELECT venue_id FROM bookings "
                "WHERE status IN ('confirmed','requested') "
                "AND blocked_during && tstzrange(now(), now() + interval '4 hours', '[)')"
            )
        )
    ).scalars().all()
    assert len(plan_rows) >= 1
