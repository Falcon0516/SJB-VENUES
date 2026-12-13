"""Tests for Track 2B: AI Venue Concierge (/customiser/ask), alias normalization, sports suitability, and LLM fallback."""

from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta

import pytest
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse, NoneLLMAdapter
from app.adapters.registry import get_adapters
from app.core.config import Settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    BookingMode,
    Locale,
    RenterCategory,
    VenueStatus,
    VersionedDocStatus,
)
from app.core.models.content import CmsBlock, CustomiserRequest
from app.core.models.venues import (
    Addon,
    Facility,
    RateCard,
    Venue,
    VenueAddon,
    VenueFacility,
)
from app.core.publishing import entity_storage_key
from app.core.redis import get_redis
from app.main import create_app
from app.modules.customiser.explainer import validate_concierge_answer
from app.modules.customiser.repository import load_candidate_venues
from app.modules.customiser.router import router as customiser_router
from app.modules.customiser.rules_parser import (
    normalize_customiser_answers,
    normalize_facility_slug,
    parse_with_rules,
)
from app.modules.customiser.scorer import VenueCandidateData, score_candidates
from tests.conftest import FakeAdapterBundle, build_fake_adapters


class MockGrokLLMAdapter(LLMAdapter):
    """Simulates a Grok / OpenAI-compatible LLM adapter with inspectable prompts."""

    def __init__(self, reply: str | None = None, *, raise_exc: Exception | None = None) -> None:
        self.reply = reply
        self.raise_exc = raise_exc
        self.calls: int = 0
        self.last_system_prompt: str = ""
        self.last_user_prompt: str = ""
        self.last_max_tokens: int = 0

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        self.calls += 1
        self.last_system_prompt = system_prompt
        self.last_user_prompt = user_prompt
        self.last_max_tokens = max_tokens
        if self.raise_exc is not None:
            raise self.raise_exc
        if self.reply is None:
            return None
        return LLMResponse(
            text=self.reply,
            input_tokens=320,
            output_tokens=140,
            model="grok-3-mini",
            provider="grok",
        )


@pytest.fixture
async def ask_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> AsyncIterator[tuple[AsyncClient, FakeAdapterBundle]]:
    adapters = build_fake_adapters(test_settings)
    app = create_app(test_settings)
    existing_paths = set(app.openapi().get("paths", {}).keys())
    if "/api/v1/customiser/ask" not in existing_paths:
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


async def _seed_campus_catalog(db: AsyncSession) -> dict[str, Venue]:
    """Seed representative SJBIT venues with kebab-case facilities, rules, seating layouts, and rate cards."""
    fac_ac = Facility(id=new_uuid7(), slug="air-conditioning", name="Central Air Conditioning", icon="ac")
    fac_audio = Facility(id=new_uuid7(), slug="audio-system", name="Concert Sound System", icon="speakers")
    fac_proj = Facility(id=new_uuid7(), slug="projection", name="HD Laser Projection", icon="projector")
    fac_light = Facility(id=new_uuid7(), slug="stage-lighting", name="Stage Lighting Rig", icon="lighting")
    fac_power = Facility(id=new_uuid7(), slug="power-backup", name="DG Power Backup", icon="power")
    fac_wheel = Facility(id=new_uuid7(), slug="wheelchair-access", name="Wheelchair Accessible", icon="accessibility")
    fac_wifi = Facility(id=new_uuid7(), slug="wifi", name="High-Speed Campus Wi-Fi", icon="wifi")
    fac_change = Facility(id=new_uuid7(), slug="changing-rooms", name="Athlete Changing Rooms", icon="locker")

    addon_mic = Addon(
        id=new_uuid7(),
        slug="wireless-mic",
        name="Wireless Microphone",
        unit="event",
        price_paise=50_000,
        min_qty=1,
        max_qty=10,
    )

    v_aud = Venue(
        id=new_uuid7(),
        slug="main-auditorium",
        name="Main Auditorium",
        category="auditorium",
        description="<p>Flagship 1,000-seat proscenium auditorium for convocations and cultural fests.</p>",
        capacity=1000,
        location_text="Central Academic Block, Ground Floor, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["main_auditorium", "auditorium", "ac", "stage"],
        rules_text="<ul><li>No food or beverages inside tiered seating; catering permitted in the foyer atrium only.</li></ul>",
        cleaning_fee_paise=200_000,
        sort_order=1,
    )
    v_csc = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        category="seminar_hall",
        description="<p>120-seat technical seminar hall in Computer Science block with dual laser projection.</p>",
        capacity=120,
        location_text="Computer Science & Engineering Block, 2nd Floor, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["seminar", "tech", "ac", "hackathon"],
        rules_text="<ul><li>Coordinate AV console handover with the assigned venue coordinator 15 minutes early.</li></ul>",
        cleaning_fee_paise=50_000,
        sort_order=2,
    )
    v_stadium = Venue(
        id=new_uuid7(),
        slug="indoor-stadium",
        name="Indoor Stadium",
        category="sports",
        description="<p>800-spectator indoor multipurpose arena with competition-grade maple hardwood flooring and gallery bleachers.</p>",
        capacity=800,
        location_text="Sports & Recreation Complex, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["sports", "arena", "large"],
        rules_text="<ul><li>Non-marking athletic footwear is mandatory on the hardwood court surface.</li></ul>",
        cleaning_fee_paise=150_000,
        sort_order=3,
    )
    v_dept = Venue(
        id=new_uuid7(),
        slug="dept-seminar-hall",
        name="Department Seminar Hall",
        category="seminar_hall",
        description="<p>60-seat academic seminar room available for instant booking.</p>",
        capacity=60,
        location_text="Academic Block B, First Floor, SJBIT Campus",
        booking_mode=BookingMode.INSTANT.value,
        status=VenueStatus.ACTIVE.value,
        tags=["instant", "seminar", "workshop", "ac"],
        rules_text="<ul><li>Instant booking holds the slot for 15 minutes during payment checkout.</li></ul>",
        cleaning_fee_paise=35_000,
        sort_order=4,
    )

    db.add_all(
        [
            fac_ac,
            fac_audio,
            fac_proj,
            fac_light,
            fac_power,
            fac_wheel,
            fac_wifi,
            fac_change,
            addon_mic,
            v_aud,
            v_csc,
            v_stadium,
            v_dept,
        ]
    )
    await db.flush()

    db.add_all(
        [
            # Main Auditorium facilities
            VenueFacility(venue_id=v_aud.id, facility_id=fac_ac.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_audio.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_proj.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_light.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_power.id),
            VenueFacility(venue_id=v_aud.id, facility_id=fac_wheel.id),
            # CSC Seminar Hall facilities
            VenueFacility(venue_id=v_csc.id, facility_id=fac_ac.id),
            VenueFacility(venue_id=v_csc.id, facility_id=fac_audio.id),
            VenueFacility(venue_id=v_csc.id, facility_id=fac_proj.id),
            VenueFacility(venue_id=v_csc.id, facility_id=fac_wifi.id),
            VenueFacility(venue_id=v_csc.id, facility_id=fac_power.id),
            # Indoor Stadium facilities
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_audio.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_change.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_power.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_wheel.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_wifi.id),
            # Dept Seminar Hall facilities
            VenueFacility(venue_id=v_dept.id, facility_id=fac_ac.id),
            VenueFacility(venue_id=v_dept.id, facility_id=fac_proj.id),
            VenueFacility(venue_id=v_dept.id, facility_id=fac_wifi.id),
            VenueFacility(venue_id=v_dept.id, facility_id=fac_power.id),
            # Addon
            VenueAddon(venue_id=v_aud.id, addon_id=addon_mic.id),
            VenueAddon(venue_id=v_csc.id, addon_id=addon_mic.id),
            # Rate cards
            RateCard(
                venue_id=v_aud.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                hourly_paise=650_000,
                half_day_paise=3_000_000,
                full_day_paise=5_000_000,
                half_day_hours=6,
                full_day_hours=10,
            ),
            RateCard(
                venue_id=v_csc.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                hourly_paise=200_000,
                half_day_paise=800_000,
                full_day_paise=1_400_000,
                half_day_hours=5,
                full_day_hours=10,
            ),
            RateCard(
                venue_id=v_stadium.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                hourly_paise=450_000,
                half_day_paise=2_000_000,
                full_day_paise=3_500_000,
                half_day_hours=5,
                full_day_hours=10,
            ),
            RateCard(
                venue_id=v_dept.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                hourly_paise=120_000,
                half_day_paise=480_000,
                full_day_paise=850_000,
                half_day_hours=5,
                full_day_hours=10,
            ),
            # Published seating layouts metadata
            CmsBlock(
                key=entity_storage_key("venue", v_csc.id),
                locale=Locale.EN.value,
                version=1,
                status=VersionedDocStatus.PUBLISHED.value,
                content={"seating_layouts": {"theatre": 120, "classroom": 80}},
            ),
            CmsBlock(
                key=entity_storage_key("venue", v_stadium.id),
                locale=Locale.EN.value,
                version=1,
                status=VersionedDocStatus.PUBLISHED.value,
                content={"seating_layouts": {"theatre": 800, "tournament": 650}},
            ),
        ]
    )
    await db.commit()
    return {
        "auditorium": v_aud,
        "csc": v_csc,
        "stadium": v_stadium,
        "dept": v_dept,
    }


def test_schema_alias_and_kebab_facility_normalization() -> None:
    assert normalize_facility_slug("audio-system") == "audio"
    assert normalize_facility_slug("projection") == "projector"
    assert normalize_facility_slug("stage-lighting") == "lighting"
    assert normalize_facility_slug("air-conditioning") == "ac"
    assert normalize_facility_slug("wheelchair-access") == "accessibility"
    assert normalize_facility_slug("power-backup") == "power_backup"

    norm = normalize_customiser_answers(
        {
            "occupancy": 100,
            "stage_area": True,
            "air_conditioning": True,
            "wheelchair_access": True,
            "budget_inr": 25000,
            "facilities": ["audio-system", "projection", "stage-lighting", "power-backup"],
        }
    )
    assert norm["stage"] is True
    assert norm["ac"] is True
    assert norm["accessibility"] is True
    assert norm["budget_paise"] == 2_500_000
    assert norm["facilities"] == ["audio", "projector", "lighting", "power_backup"]

    # Guided form aliases + kebab-case facilities match seeded snake/kebab venue facilities
    v_aud = Venue(
        id=new_uuid7(),
        slug="main-aud",
        name="Main Auditorium",
        category="auditorium",
        description="Auditorium",
        capacity=1000,
        location_text="Main Block",
        booking_mode="request",
        status="active",
        tags=["stage", "auditorium"],
    )
    facs = [
        Facility(id=new_uuid7(), slug="audio-system", name="Concert Sound System", icon="speakers"),
        Facility(id=new_uuid7(), slug="projection", name="HD Laser Projection", icon="projector"),
        Facility(id=new_uuid7(), slug="stage-lighting", name="Stage Lighting Rig", icon="lighting"),
        Facility(id=new_uuid7(), slug="air-conditioning", name="Central AC", icon="ac"),
        Facility(id=new_uuid7(), slug="wheelchair-access", name="Wheelchair Accessible", icon="accessibility"),
        Facility(id=new_uuid7(), slug="power-backup", name="DG Power Backup", icon="power"),
    ]
    cand = VenueCandidateData(
        venue=v_aud,
        cover_media=None,
        facilities=facs,
        addons=[],
        rate_cards=[
            RateCard(
                venue_id=v_aud.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=2_000_000,
                full_day_paise=3_500_000,
                half_day_hours=6,
                full_day_hours=10,
            )
        ],
    )
    results, _ = score_candidates(
        [cand],
        answers={
            "occupancy": 500,
            "stage_area": True,
            "air_conditioning": True,
            "wheelchair_access": True,
            "budget_inr": 40000,
            "facilities": ["audio-system", "projection", "stage-lighting", "power-backup"],
        },
        weights=None,
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": False},
        default_hours={},
    )
    assert len(results) == 1
    assert results[0].score_components["facility_match"] == 1.0


def test_rules_parser_detects_indoor_sports_and_activities() -> None:
    parsed = parse_with_rules("Can we host an indoor badminton and table tennis tournament for 60 players?")
    assert parsed.fields["event_type"] == "sports"
    assert parsed.fields["occupancy"] == 60
    assert "badminton" in parsed.fields["activity_keywords"]
    assert "table_tennis" in parsed.fields["activity_keywords"]

    tt_parsed = parse_with_rules("Looking for TT, chess and carrom indoor games space for 40 students")
    assert tt_parsed.fields["event_type"] == "sports"
    assert set(["table_tennis", "chess", "carrom", "indoor_games"]).issubset(
        set(tt_parsed.fields["activity_keywords"])
    )


async def test_repository_loads_complete_catalog_context(seeded_db: AsyncSession) -> None:
    venues = await _seed_campus_catalog(seeded_db)
    candidates = await load_candidate_venues(seeded_db, attendees=0)
    by_slug = {c.venue.slug: c for c in candidates}

    assert set(by_slug.keys()) >= {"main-auditorium", "csc-seminar-hall", "indoor-stadium", "dept-seminar-hall"}
    stadium = by_slug["indoor-stadium"]
    assert stadium.category == "sports"
    assert "hardwood flooring" in stadium.description
    assert stadium.rules_text == "Non-marking athletic footwear is mandatory on the hardwood court surface."
    assert stadium.seating_layouts == {"theatre": 800, "tournament": 650}
    assert stadium.booking_mode == BookingMode.REQUEST.value
    assert "audio-system" in stadium.facility_slugs
    assert "Concert Sound System" in stadium.facility_names
    assert RenterCategory.EXTERNAL_ORGANISATION.value in stadium.base_rates
    assert stadium.base_rates[RenterCategory.EXTERNAL_ORGANISATION.value]["half_day_paise"] == 2_000_000
    assert by_slug["csc-seminar-hall"].venue.id == venues["csc"].id
    assert by_slug["csc-seminar-hall"].seating_layouts == {"theatre": 120, "classroom": 80}


async def test_ask_indoor_badminton_table_tennis_boosts_sports_venue_with_rules_and_redirect(
    ask_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, _adapters = ask_client
    venues = await _seed_campus_catalog(seeded_db)

    resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Can we play indoor badminton or table tennis for 50 people next Saturday?"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["source"] == "rules"
    assert len(data["matches"]) >= 1

    top = data["matches"][0]
    assert top["venue"]["slug"] == "indoor-stadium"
    assert top["venue"]["name"] == "Indoor Stadium"
    assert top["rules_note"] == "Non-marking athletic footwear is mandatory on the hardwood court surface."
    assert top["redirect"]["venue_detail_path"] == "/venues/indoor-stadium"
    assert top["redirect"]["book_path"] == "/venues/indoor-stadium/book"
    assert top["redirect"]["prefill"]["venue_id"] == str(venues["stadium"].id)
    assert top["redirect"]["prefill"]["attendees"] == 50
    assert top["redirect"]["prefill"]["layout"] == "court"
    assert "Indoor Stadium" in data["formatted_answer"]
    assert "Non-marking athletic footwear" in data["formatted_answer"]
    assert len(data["example_prompts"]) >= 3


async def test_ask_occupancy_and_budget_returns_formatted_response_with_prefill(
    ask_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, _adapters = ask_client
    await _seed_campus_catalog(seeded_db)

    future_date = (datetime.now(UTC) + timedelta(days=6)).strftime("%Y-%m-%d")
    resp = await client.post(
        "/api/v1/customiser/ask",
        json={
            "query": (
                f"Need an AC seminar hall for 100 guests on {future_date} from 10am to 3pm "
                "with projector and Wi-Fi under ₹15,000. My email is user@test.in."
            )
        },
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["source"] == "rules"
    assert "[REDACTED_EMAIL]" in data["query"]
    assert "user@test.in" not in data["query"]
    assert len(data["matches"]) >= 1

    top = data["matches"][0]
    assert top["venue"]["slug"] == "csc-seminar-hall"
    assert top["estimated_cost_paise"] <= 1_500_000
    assert top["redirect"]["venue_detail_path"] == "/venues/csc-seminar-hall"
    assert top["redirect"]["book_path"] == "/venues/csc-seminar-hall/book"
    assert top["redirect"]["prefill"]["attendees"] == 100
    assert top["redirect"]["prefill"]["range"] is not None
    assert "CSC Seminar Hall" in data["formatted_answer"]

    # Confirm redacted history persisted
    stored = (await seeded_db.execute(select(CustomiserRequest))).scalars().all()
    assert len(stored) == 1
    assert "user@test.in" not in (stored[0].raw_text or "")


async def test_ask_direct_named_venue_query_csc_seminar_hall(
    ask_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, _adapters = ask_client
    await _seed_campus_catalog(seeded_db)

    resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Tell me about CSC Seminar Hall"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["source"] == "rules"
    assert data["matches"][0]["venue"]["name"] == "CSC Seminar Hall"
    assert data["matches"][0]["redirect"]["venue_detail_path"] == "/venues/csc-seminar-hall"
    assert "CSC Seminar Hall" in data["formatted_answer"]
    assert "120" in data["formatted_answer"]
    assert "AV console handover" in data["formatted_answer"]

    # Also verify "CSE Seminar Hall" alias resolves directly to CSC Seminar Hall
    alias_resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "What is the capacity and rules for CSE Seminar Hall?"},
    )
    assert alias_resp.status_code == 200
    assert alias_resp.json()["matches"][0]["venue"]["slug"] == "csc-seminar-hall"


async def test_ask_grok_llm_integration_and_hallucination_or_none_fallback(
    ask_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, adapters = ask_client
    await _seed_campus_catalog(seeded_db)

    # 1. Mocked Grok/OpenAI-compatible LLM returns valid catalog-grounded answer
    grok = MockGrokLLMAdapter(
        reply=(
            "### Best Venue: Indoor Stadium\n\n"
            "The **Indoor Stadium** (800 capacity) has a competition-grade maple hardwood floor ideal for "
            "indoor badminton and table tennis.\n\n"
            "- **Rule:** Non-marking athletic footwear is mandatory on the hardwood court surface.\n"
            "- **Estimated Cost:** ₹23,600 (half-day)"
        )
    )
    adapters.registry.llm = grok  # type: ignore[misc]

    resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Where can we play indoor badminton for 40 students?"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert grok.calls == 1
    assert grok.last_max_tokens == 450
    assert "Full active venue catalog" in grok.last_user_prompt
    assert "Indoor Stadium" in grok.last_user_prompt
    assert "Non-marking athletic footwear" in grok.last_user_prompt
    assert data["source"] == "llm"
    assert "Indoor Stadium" in data["formatted_answer"]

    # 2. Hallucinated fake venue -> validator rejects -> falls back cleanly to rules
    assert not validate_concierge_answer(
        "You should book the Grand Royal Banquet Hall for 500 guests.",
        catalog_names=["Main Auditorium", "CSC Seminar Hall", "Indoor Stadium", "Department Seminar Hall"],
    )
    adapters.registry.llm = MockGrokLLMAdapter(
        reply="Book the Royal Emerald Auditorium for your badminton match!"
    )
    bad_resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Where can we play indoor badminton for 40 students?"},
    )
    assert bad_resp.status_code == 200
    assert bad_resp.json()["source"] == "rules"
    assert "Indoor Stadium" in bad_resp.json()["formatted_answer"]

    # 3. LLM timeout -> deterministic rules fallback
    adapters.registry.llm = MockGrokLLMAdapter(raise_exc=TimeoutError("LLM timed out"))  # type: ignore[misc]
    timeout_resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Need a hall for 50000 guests with stage"},
    )
    assert timeout_resp.status_code == 200
    timeout_data = timeout_resp.json()
    assert timeout_data["source"] == "rules"
    assert len(timeout_data["matches"]) >= 1
    assert timeout_data["matches"][0]["redirect"]["venue_detail_path"].startswith("/venues/")

    # 4. NoneLLMAdapter -> deterministic rules fallback
    adapters.registry.llm = NoneLLMAdapter()  # type: ignore[misc]
    none_resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "What are the rules for indoor games?"},
    )
    assert none_resp.status_code == 200
    none_data = none_resp.json()
    assert none_data["source"] == "rules"
    assert len(none_data["matches"]) >= 1
    assert none_data["matches"][0]["venue"]["slug"] == "indoor-stadium"
