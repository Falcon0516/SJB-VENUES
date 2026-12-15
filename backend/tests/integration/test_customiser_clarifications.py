"""Integration tests for Track A: LLM <think> stripping, Groq default model, fuzzy venue aliases, sports boost, and multi-turn clarifications."""

from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
from httpx import ASGITransport, AsyncClient
from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse, OpenAILLMAdapter, build_llm_adapter
from app.adapters.registry import get_adapters
from app.core.config import Settings
from app.core.database import get_db, new_uuid7
from app.core.enums import (
    BookingMode,
    LLMProviderType,
    RenterCategory,
    VenueStatus,
)
from app.core.models.venues import Facility, RateCard, Venue, VenueFacility
from app.core.redis import get_redis
from app.main import create_app
from app.modules.customiser.rules_parser import extract_venue_name_mentions, parse_with_rules
from app.modules.customiser.scorer import VenueCandidateData, score_candidates
from tests.conftest import FakeAdapterBundle, build_fake_adapters


class _FakeHttpClient:
    def __init__(self, payload: dict[str, Any]) -> None:
        self._payload = payload
        self.calls: list[dict[str, Any]] = []

    async def __aenter__(self) -> "_FakeHttpClient":
        return self

    async def __aexit__(self, *args: object) -> None:
        return None

    async def post(
        self,
        url: str,
        *,
        headers: dict[str, str] | None = None,
        json: dict[str, Any] | None = None,
    ) -> httpx.Response:
        self.calls.append({"url": url, "headers": headers or {}, "json": json or {}})
        req = httpx.Request("POST", url)
        return httpx.Response(200, json=self._payload, request=req)


class _ScriptedLLM(LLMAdapter):
    def __init__(self, reply: str) -> None:
        self.reply = reply
        self.calls = 0

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        self.calls += 1
        return LLMResponse(
            text=self.reply,
            input_tokens=150,
            output_tokens=120,
            model="qwen/qwen3.8-27b",
            provider="groq",
        )


@pytest.fixture
async def customiser_ask_client(
    seeded_db: AsyncSession,
    redis_client: Redis,
    test_settings: Settings,
) -> AsyncIterator[tuple[AsyncClient, FakeAdapterBundle]]:
    adapters = build_fake_adapters(test_settings)
    app = create_app(test_settings)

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


async def _seed_campus_venues(db: AsyncSession) -> dict[str, Venue]:
    fac_ac = Facility(id=new_uuid7(), slug="air-conditioning", name="Central AC", icon="ac")
    fac_audio = Facility(id=new_uuid7(), slug="audio-system", name="Audio System", icon="speakers")
    fac_proj = Facility(id=new_uuid7(), slug="projection", name="Projector", icon="projector")
    fac_wifi = Facility(id=new_uuid7(), slug="wifi", name="Campus Wi-Fi", icon="wifi")
    fac_change = Facility(id=new_uuid7(), slug="changing-rooms", name="Changing Rooms", icon="locker")

    v_aud = Venue(
        id=new_uuid7(),
        slug="main-auditorium",
        name="Main Auditorium",
        category="auditorium",
        description="1000-seat flagship auditorium with stage.",
        capacity=1000,
        location_text="Central Academic Block, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["main_auditorium", "auditorium", "ac", "stage"],
        rules_text="No food inside seating.",
        sort_order=1,
    )
    v_gallery = Venue(
        id=new_uuid7(),
        slug="sjbit-gallery",
        name="SJBIT Gallery",
        category="gallery",
        description="150-seat exhibition gallery.",
        capacity=150,
        location_text="BGS Atrium Wing, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["gallery", "exhibition", "ac"],
        sort_order=2,
    )
    v_csc = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        category="seminar_hall",
        department_code="CSC",
        description="120-seat technical seminar hall in Computer Science block.",
        capacity=120,
        location_text="Computer Science Block, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["seminar", "tech", "ac"],
        rules_text="Coordinate AV console handover 15 minutes early.",
        sort_order=3,
    )
    v_ise = Venue(
        id=new_uuid7(),
        slug="ise-seminar-hall",
        name="ISE Seminar Hall",
        category="seminar_hall",
        department_code="ISE",
        description="60-seat seminar hall in Information Science block.",
        capacity=60,
        location_text="Information Science & Engineering Block, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["seminar", "tech", "ac"],
        rules_text="Academic department hall.",
        sort_order=4,
    )
    v_dept = Venue(
        id=new_uuid7(),
        slug="dept-seminar-hall",
        name="Department Seminar Hall",
        category="seminar_hall",
        department_code="DEPT",
        description="60-seat instant booking seminar room.",
        capacity=60,
        location_text="Academic Block B, SJBIT Campus",
        booking_mode=BookingMode.INSTANT.value,
        status=VenueStatus.ACTIVE.value,
        tags=["instant", "seminar", "ac"],
        sort_order=5,
    )
    v_stadium = Venue(
        id=new_uuid7(),
        slug="indoor-stadium",
        name="Indoor Stadium",
        category="sports",
        description="800-spectator indoor multipurpose arena with maple hardwood flooring.",
        capacity=800,
        location_text="Sports Complex, SJBIT Campus",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        tags=["sports", "arena", "large"],
        rules_text="Non-marking athletic footwear is mandatory on the hardwood court surface.",
        sort_order=6,
    )

    db.add_all(
        [
            fac_ac,
            fac_audio,
            fac_proj,
            fac_wifi,
            fac_change,
            v_aud,
            v_gallery,
            v_csc,
            v_ise,
            v_dept,
            v_stadium,
        ]
    )
    await db.flush()

    for v in (v_aud, v_gallery, v_csc, v_ise, v_dept):
        db.add_all(
            [
                VenueFacility(venue_id=v.id, facility_id=fac_ac.id),
                VenueFacility(venue_id=v.id, facility_id=fac_proj.id),
                VenueFacility(venue_id=v.id, facility_id=fac_wifi.id),
            ]
        )
    db.add_all(
        [
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_audio.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_change.id),
            VenueFacility(venue_id=v_stadium.id, facility_id=fac_wifi.id),
            RateCard(
                venue_id=v_aud.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=3_000_000,
                full_day_paise=5_000_000,
            ),
            RateCard(
                venue_id=v_gallery.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=1_000_000,
                full_day_paise=1_800_000,
            ),
            RateCard(
                venue_id=v_csc.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=800_000,
                full_day_paise=1_400_000,
            ),
            RateCard(
                venue_id=v_ise.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=500_000,
                full_day_paise=900_000,
            ),
            RateCard(
                venue_id=v_dept.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=480_000,
                full_day_paise=850_000,
            ),
            RateCard(
                venue_id=v_stadium.id,
                renter_category=RenterCategory.EXTERNAL_ORGANISATION.value,
                half_day_paise=2_000_000,
                full_day_paise=3_500_000,
            ),
        ]
    )
    await db.commit()
    return {
        "auditorium": v_aud,
        "gallery": v_gallery,
        "csc": v_csc,
        "ise": v_ise,
        "dept": v_dept,
        "stadium": v_stadium,
    }


async def test_openai_llm_adapter_groq_default_and_think_stripping(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.delenv("LLM_MODEL", raising=False)
    monkeypatch.delenv("LLM_BASE_URL", raising=False)

    # 1. Unified Groq default model in OpenAILLMAdapter & build_llm_adapter
    direct_groq = OpenAILLMAdapter("gsk-test", provider_name=LLMProviderType.GROQ.value)
    assert direct_groq.model == "qwen/qwen3.8-27b"
    assert "api.groq.com" in direct_groq.base_url

    built_groq = build_llm_adapter(
        Settings(_env_file=None, llm_provider=LLMProviderType.GROQ, llm_api_key="gsk-test")
    )
    assert isinstance(built_groq, OpenAILLMAdapter)
    assert built_groq.model == "qwen/qwen3.8-27b"

    # 2. Defensive <think>...</think> stripping on complete()
    fake_client = _FakeHttpClient(
        {
            "choices": [
                {
                    "message": {
                        "content": "<think>\nLet me reason step by step...\n</think>\n\n### Summary\nIndoor Stadium is best."
                    }
                }
            ],
            "usage": {"prompt_tokens": 25, "completion_tokens": 18},
        }
    )
    monkeypatch.setattr(httpx, "AsyncClient", lambda **kwargs: fake_client)

    res = await direct_groq.complete(system_prompt="sys", user_prompt="usr")
    assert res is not None
    assert "<think>" not in res.text
    assert res.text == "### Summary\nIndoor Stadium is best."

    # 3. Unclosed <think> tag truncated at max_tokens is stripped cleanly
    unclosed_client = _FakeHttpClient(
        {
            "choices": [
                {
                    "message": {
                        "content": "### Summary\nVerified answer.<think>internal reasoning cut off"
                    }
                }
            ],
            "usage": {"prompt_tokens": 10, "completion_tokens": 10},
        }
    )
    monkeypatch.setattr(httpx, "AsyncClient", lambda **kwargs: unclosed_client)
    res2 = await direct_groq.complete(system_prompt="sys", user_prompt="usr")
    assert res2 is not None
    assert res2.text == "### Summary\nVerified answer."


def test_rules_parser_playing_keywords_and_fuzzy_venue_aliases() -> None:
    for phrase in (
        "60 people will be playing",
        "Can we play indoor games here?",
        "Hosting an athletic match for 60 students",
        "Looking for a space for games",
    ):
        parsed = parse_with_rules(phrase)
        assert parsed.fields["event_type"] == "sports", f"Failed on: {phrase}"
        assert "indoor_games" in (parsed.fields.get("activity_keywords") or []), f"Failed on: {phrase}"

    catalog = [
        ("Main Auditorium", "main-auditorium", "Central Academic Block", None),
        ("SJBIT Gallery", "sjbit-gallery", "BGS Atrium Wing", None),
        ("CSC Seminar Hall", "csc-seminar-hall", "Computer Science Block", "CSC"),
        ("ISE Seminar Hall", "ise-seminar-hall", "Information Science Block", "ISE"),
        ("Department Seminar Hall", "dept-seminar-hall", "Academic Block B", "DEPT"),
        ("Indoor Stadium", "indoor-stadium", "Sports Complex", None),
    ]

    assert "Indoor Stadium" in extract_venue_name_mentions("indor stadium for 60 people", catalog)
    assert "Indoor Stadium" in extract_venue_name_mentions("badminton stadium booking", catalog)
    assert "Indoor Stadium" in extract_venue_name_mentions("need a badminton court", catalog)
    assert "CSC Seminar Hall" in extract_venue_name_mentions("cse seminar for 100", catalog)
    assert "CSC Seminar Hall" in extract_venue_name_mentions("csc seminar tomorrow", catalog)
    assert "ISE Seminar Hall" in extract_venue_name_mentions("ise seminar for 60", catalog)
    assert "SJBIT Gallery" in extract_venue_name_mentions("sjb gallery event", catalog)
    assert "Main Auditorium" in extract_venue_name_mentions("main auditorium convocation", catalog)
    assert "Main Auditorium" in extract_venue_name_mentions("need the auditorium", catalog)


def test_scorer_no_penalty_for_60_person_sports_at_indoor_stadium_and_dept_matching() -> None:
    v_stadium = Venue(
        id=new_uuid7(),
        slug="indoor-stadium",
        name="Indoor Stadium",
        category="sports",
        description="800-seat sports arena with hardwood floor.",
        capacity=800,
        location_text="Sports Complex",
        booking_mode="request",
        status="active",
        tags=["sports", "arena"],
    )
    v_ise = Venue(
        id=new_uuid7(),
        slug="ise-seminar-hall",
        name="ISE Seminar Hall",
        category="seminar_hall",
        department_code="ISE",
        description="60-seat ISE seminar room.",
        capacity=60,
        location_text="ISE Block",
        booking_mode="request",
        status="active",
        tags=["seminar"],
    )
    v_csc = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        category="seminar_hall",
        department_code="CSC",
        description="120-seat CSC seminar room.",
        capacity=120,
        location_text="CSC Block",
        booking_mode="request",
        status="active",
        tags=["seminar"],
    )
    candidates = [
        VenueCandidateData(venue=v_ise, cover_media=None, facilities=[], addons=[], rate_cards=[]),
        VenueCandidateData(venue=v_csc, cover_media=None, facilities=[], addons=[], rate_cards=[]),
        VenueCandidateData(venue=v_stadium, cover_media=None, facilities=[], addons=[], rate_cards=[]),
    ]

    # 60 people playing -> Indoor Stadium NOT penalized to 0.20, beats 60-seat ISE Seminar Hall
    results, _ = score_candidates(
        candidates,
        answers={"occupancy": 60, "event_type": "sports", "activity_keywords": ["indoor_games"]},
        weights=None,
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": False},
        default_hours={},
    )
    assert results[0].venue.name == "Indoor Stadium"
    assert results[0].score_components["capacity_fit"] >= 0.85

    # Explicit preferred_venue_names=["Indoor Stadium"] for 60 attendees also avoids 0.20 cap penalty
    pref_results, _ = score_candidates(
        candidates,
        answers={"occupancy": 60, "preferred_venue_names": ["Indoor Stadium"]},
        weights=None,
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": False},
        default_hours={},
    )
    assert pref_results[0].venue.name == "Indoor Stadium"
    assert pref_results[0].score_components["capacity_fit"] >= 0.85

    # Department code / name matching for ISE & CSC seminar halls
    ise_res, _ = score_candidates(
        candidates,
        answers={"occupancy": 60, "preferred_venue_names": ["ISE"]},
        weights=None,
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": False},
        default_hours={},
    )
    assert ise_res[0].venue.name == "ISE Seminar Hall"

    csc_res, _ = score_candidates(
        candidates,
        answers={"occupancy": 60, "preferred_venue_names": ["CSC"]},
        weights=None,
        pricing_rules=[],
        tax_config={"gst_enabled": False},
        deposit_policy={"enabled": False},
        default_hours={},
    )
    assert csc_res[0].venue.name == "CSC Seminar Hall"


async def test_ask_clarification_gate_and_multiturn_resolution(
    customiser_ask_client: tuple[AsyncClient, FakeAdapterBundle],
    seeded_db: AsyncSession,
) -> None:
    client, adapters = customiser_ask_client
    await _seed_campus_venues(seeded_db)

    # 1. Turn 1: "60 people will be playing at indoor stadium" -> triggers clarification, keeps Indoor Stadium #1
    turn1 = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "60 people will be playing at indoor stadium"},
    )
    assert turn1.status_code == 200
    d1 = turn1.json()
    assert d1["needs_clarification"] is True
    assert len(d1["clarifying_questions"]) >= 1
    q1 = d1["clarifying_questions"][0]
    assert q1["question"]
    intents = {opt["intent"] for opt in q1["options"]}
    assert {"sports_indoor_stadium", "seminar_hall", "add_details"}.issubset(intents)
    assert d1["matches"][0]["venue"]["slug"] == "indoor-stadium"
    assert "Confirmation needed" in d1["formatted_answer"]
    block_kinds_1 = [b["kind"] for b in d1["blocks"]]
    assert "clarification" in block_kinds_1
    assert any(b.get("title") == "Confirmation needed" for b in d1["blocks"])

    # 2. Turn 2A: User replies in history with badminton + date + hours -> clears clarification, keeps occupancy 60
    future_dt = datetime.now(UTC) + timedelta(days=5)
    if future_dt.weekday() == 6:
        future_dt += timedelta(days=1)
    future_date = future_dt.strftime("%Y-%m-%d")
    turn2_history = await client.post(
        "/api/v1/customiser/ask",
        json={
            "query": f"Indoor badminton match on {future_date} from 9am to 1pm",
            "history": [
                {"role": "user", "content": "60 people will be playing at indoor stadium"},
                {"role": "assistant", "content": d1["formatted_answer"]},
            ],
        },
    )
    assert turn2_history.status_code == 200
    d2 = turn2_history.json()
    assert d2["needs_clarification"] is False
    assert d2["clarifying_questions"] == []
    assert d2["matches"][0]["venue"]["slug"] == "indoor-stadium"
    assert d2["matches"][0]["redirect"]["prefill"]["attendees"] == 60
    assert d2["matches"][0]["redirect"]["prefill"]["range"] is not None
    assert "### Summary" in d2["formatted_answer"]
    assert "### Why This Matches" in d2["formatted_answer"]
    assert "### Facilities & Logistics" in d2["formatted_answer"]
    assert "### Next Steps" in d2["formatted_answer"]
    assert len(d2["blocks"]) >= 3
    assert any(b["kind"] == "actions" for b in d2["blocks"])

    # 3. Turn 2B: User selects confirmed_intent="seminar_hall" -> switches cleanly to seminar hall
    turn2_intent = await client.post(
        "/api/v1/customiser/ask",
        json={
            "query": "60 people will be playing at indoor stadium",
            "confirmed_intent": "seminar_hall",
        },
    )
    assert turn2_intent.status_code == 200
    d3 = turn2_intent.json()
    assert d3["needs_clarification"] is False
    assert d3["matches"][0]["venue"]["category"] == "seminar_hall"

    # 4. Department seminar alias query resolves ISE Seminar Hall cleanly without clarification
    ise_resp = await client.post(
        "/api/v1/customiser/ask",
        json={"query": "Tell me about ISE seminar hall for 60 attendees"},
    )
    assert ise_resp.status_code == 200
    assert ise_resp.json()["needs_clarification"] is False
    assert ise_resp.json()["matches"][0]["venue"]["slug"] == "ise-seminar-hall"

    # 5. LLM mode with structured blocks
    adapters.registry.llm = _ScriptedLLM(  # type: ignore[misc]
        "### Summary\nIndoor Stadium is ideal for 60 players.\n\n### Why This Matches\n- Hardwood sports court\n- Non-marking athletic footwear is mandatory on the hardwood court surface."
    )
    llm_resp = await client.post(
        "/api/v1/customiser/ask",
        json={
            "query": f"Indoor badminton for 60 people on {future_date} from 9am to 1pm",
            "confirmed_intent": "sports_indoor_stadium",
        },
    )
    assert llm_resp.status_code == 200
    d_llm = llm_resp.json()
    assert d_llm["source"] == "llm"
    assert any(b["kind"] == "summary" for b in d_llm["blocks"])
    assert any(b["kind"] == "bullets" for b in d_llm["blocks"])
