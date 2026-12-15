"""Integration tests for Track A: Staff/Principal AI decision support, live DB checks, calendar summarizer, and formatter."""

from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, LLMResponse
from app.core.database import new_uuid7
from app.core.enums import (
    BookingMode,
    BookingStatus,
    DocumentKind,
    DocumentStatus,
    RenterCategory,
    RenterType,
    UserRoleType,
    VenueStatus,
)
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Block, Booking
from app.core.models.content import Document
from app.core.models.venues import Venue
from app.core.security import hash_password
from app.core.time import build_pg_tstzrange, ensure_utc
from app.modules.staff_ai.formatter import (
    AiFormattedBlock,
    blocks_to_markdown,
    structure_markdown_to_blocks,
)
from tests.conftest import FakeAdapterBundle

IST = ZoneInfo("Asia/Kolkata")


class _ScriptedStaffLLM(LLMAdapter):
    def __init__(self, reply: str | None = None, *, raise_exc: Exception | None = None) -> None:
        self.reply = reply
        self.raise_exc = raise_exc
        self.calls = 0
        self.last_user_prompt = ""

    async def complete(
        self,
        *,
        system_prompt: str,
        user_prompt: str,
        max_tokens: int = 512,
    ) -> LLMResponse | None:
        self.calls += 1
        self.last_user_prompt = user_prompt
        if self.raise_exc is not None:
            raise self.raise_exc
        if self.reply is None:
            return None
        return LLMResponse(
            text=self.reply,
            input_tokens=200,
            output_tokens=110,
            model="qwen/qwen3.8-27b",
            provider="groq",
        )


async def _staff_headers(
    client: AsyncClient,
    email: str = "principal@sjbit.edu.in",
    password: str = "SjbPrincipal@2026!",
) -> dict[str, str]:
    login = await client.post(
        "/api/v1/staff/auth/login", json={"email": email, "password": password}
    )
    assert login.status_code == 200
    verify = await client.post(
        "/api/v1/staff/auth/2fa/verify",
        json={"temp_token": login.json()["temp_token"], "code": "000000"},
    )
    assert verify.status_code == 200
    return {"Authorization": f"Bearer {verify.json()['access_token']}"}


async def _renter_headers(client: AsyncClient) -> dict[str, str]:
    resp = await client.post(
        "/api/v1/auth/login",
        json={"identifier": "renter.org@example.com", "password": "SjbRenter@2026!"},
    )
    assert resp.status_code == 200
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


def test_formatter_roundtrip_and_prose_structuring() -> None:
    md = (
        "<think>hidden reasoning</think>\n"
        "### Overview\n"
        "**Capacity:** 800 seats · **Booking Mode:** Request\n\n"
        "### Key Checks\n"
        "- **Time conflict (PASS):** No overlapping bookings or venue blocks.\n"
        "- **Documents:** ieee_letter.pdf (verified)\n"
    )
    extra = [
        AiFormattedBlock(
            kind="metrics",
            title="Metrics",
            items=[{"label": "Total Events", "value": "3", "tone": "navy"}],
        ),
        AiFormattedBlock(
            kind="actions",
            title="Actions",
            items=[{"label": "Review booking", "route": "/requests/123", "tone": "green"}],
        ),
    ]
    blocks = structure_markdown_to_blocks(md, extra_blocks=extra)
    kinds = [b.kind for b in blocks]
    assert "summary" not in kinds or all("<think>" not in (b.body or "") for b in blocks)
    assert "metrics" in kinds
    assert "bullets" in kinds
    assert "actions" in kinds

    rendered = blocks_to_markdown(blocks)
    assert "### Metrics" in rendered
    assert "**Total Events:** 3" in rendered
    assert "Review booking" in rendered
    assert "/requests/123" in rendered

    # Long plain prose without headings is automatically split into summary + bullets
    prose = (
        "Indoor Stadium seats 800 spectators comfortably. "
        "It features competition-grade maple hardwood flooring. "
        "Non-marking athletic footwear is mandatory on court. "
        "Power backup and changing rooms are included."
    )
    prose_blocks = structure_markdown_to_blocks(prose)
    assert prose_blocks[0].kind == "summary"
    assert prose_blocks[1].kind == "bullets"
    assert len(prose_blocks[1].items) == 2


async def test_staff_ai_rbac_guards(api_client: AsyncClient) -> None:
    # 1. Unauthenticated -> 401
    unauth = await api_client.post("/api/v1/staff/ai/ask", json={"query": "Free slots today?"})
    assert unauth.status_code == 401

    # 2. Renter -> 403
    r_headers = await _renter_headers(api_client)
    renter_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={"query": "Free slots today?"},
        headers=r_headers,
    )
    assert renter_resp.status_code == 403

    # 3. Finance role (no bookings.view permission) -> 403
    f_headers = await _staff_headers(
        api_client, email="finance@sjbit.edu.in", password="SjbFinance@2026!"
    )
    fin_resp = await api_client.post(
        "/api/v1/staff/ai/summarize",
        json={"scope": "day"},
        headers=f_headers,
    )
    assert fin_resp.status_code == 403


async def test_staff_ai_ask_free_slots_booking_checks_and_user_track_record(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
    fake_adapters: FakeAdapterBundle,
) -> None:
    target_day = (datetime.now(IST) + timedelta(days=5)).date()
    # Avoid Sunday if default hours mark Sun closed
    if target_day.weekday() == 6:
        target_day = target_day + timedelta(days=1)

    v_stadium = Venue(
        id=new_uuid7(),
        slug="indoor-stadium",
        name="Indoor Stadium",
        category="sports",
        description="800-seat sports arena.",
        capacity=800,
        location_text="Sports Complex",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        buffer_minutes=30,
        hours={
            d: {"open": "08:00", "close": "20:00", "closed": False}
            for d in ("mon", "tue", "wed", "thu", "fri", "sat")
        },
        tags=["sports", "arena"],
    )
    v_csc = Venue(
        id=new_uuid7(),
        slug="csc-seminar-hall",
        name="CSC Seminar Hall",
        category="seminar_hall",
        department_code="CSC",
        description="120-seat seminar hall.",
        capacity=120,
        location_text="CSE Block",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        buffer_minutes=30,
        hours={
            d: {"open": "08:00", "close": "20:00", "closed": False}
            for d in ("mon", "tue", "wed", "thu", "fri", "sat")
        },
        tags=["seminar"],
    )
    renter = User(
        id=new_uuid7(),
        name="Priya Nair",
        email="priya.nair@ieee-kengeri.org",
        phone="+919845011223",
        auth_providers=["password"],
        password_hash=hash_password("TestPass@123"),
        role_type=UserRoleType.RENTER.value,
        renter_type=RenterType.EXTERNAL_ORGANISATION.value,
        is_verified=True,
        is_blocked=False,
    )
    seeded_db.add_all([v_stadium, v_csc, renter])
    await seeded_db.flush()
    seeded_db.add(
        Profile(
            user_id=renter.id,
            organisation="IEEE Student Chapter Bengaluru",
            gstin="29ABCDE1234F1Z5",
        )
    )

    # Existing morning confirmed booking on Indoor Stadium: 09:00-12:00 IST (+30m buffer => 08:30-12:30 blocked)
    m_start = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 9, 0, tzinfo=IST))
    m_end = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 12, 0, tzinfo=IST))
    b_morning = Booking(
        id=new_uuid7(),
        reference="VH-2026-8101",
        user_id=renter.id,
        venue_id=v_stadium.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=m_start,
        ends_at=m_end,
        buffer_minutes=30,
        status=BookingStatus.CONFIRMED.value,
        total_paise=2_000_000,
        attendees=300,
        event_details={"title": "Intercollegiate Badminton Cup", "event_type": "sports"},
    )
    # Afternoon block on Indoor Stadium: 14:00-16:00 IST
    blk_start = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 14, 0, tzinfo=IST))
    blk_end = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 16, 0, tzinfo=IST))
    blk = Block(
        id=new_uuid7(),
        venue_id=v_stadium.id,
        range=build_pg_tstzrange(blk_start, blk_end, buffer_minutes=0),
        reason="maintenance",
        title="Hardwood Floor Polish",
        is_active=True,
    )

    # Target pending booking on CSC Seminar Hall: Robotics Workshop
    w_start = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST))
    w_end = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 13, 0, tzinfo=IST))
    b_robotics = Booking(
        id=new_uuid7(),
        reference="VH-2026-8102",
        user_id=renter.id,
        venue_id=v_csc.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=w_start,
        ends_at=w_end,
        buffer_minutes=30,
        status=BookingStatus.REQUESTED.value,
        total_paise=950_000,
        attendees=90,
        needs_principal=True,
        event_details={
            "title": "Robotics Workshop",
            "purpose": "Hands-on autonomous robotics seminar",
            "event_type": "workshop",
            "layout": "classroom",
            "billing_name": "IEEE Student Chapter Bengaluru",
        },
    )

    # Historical bookings for user track record: 2 completed, 1 cancelled, 1 rejected
    past_1 = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST) - timedelta(days=30))
    past_2 = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST) - timedelta(days=20))
    past_3 = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST) - timedelta(days=10))
    past_4 = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST) - timedelta(days=5))
    b_comp1 = Booking(
        id=new_uuid7(),
        reference="VH-2026-8001",
        user_id=renter.id,
        venue_id=v_csc.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=past_1,
        ends_at=past_1 + timedelta(hours=4),
        status=BookingStatus.COMPLETED.value,
        total_paise=800_000,
        attendees=100,
        event_details={"title": "AI Symposium 2026"},
    )
    b_comp2 = Booking(
        id=new_uuid7(),
        reference="VH-2026-8002",
        user_id=renter.id,
        venue_id=v_csc.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=past_2,
        ends_at=past_2 + timedelta(hours=3),
        status=BookingStatus.COMPLETED.value,
        total_paise=700_000,
        attendees=80,
        event_details={"title": "Cloud Bootcamp"},
    )
    b_canc = Booking(
        id=new_uuid7(),
        reference="VH-2026-8003",
        user_id=renter.id,
        venue_id=v_csc.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=past_3,
        ends_at=past_3 + timedelta(hours=3),
        status=BookingStatus.CANCELLED.value,
        total_paise=500_000,
        attendees=50,
        cancellation_reason="Sponsor rescheduled keynote speaker",
        event_details={"title": "Tech Keynote Cancelled"},
    )
    b_rej = Booking(
        id=new_uuid7(),
        reference="VH-2026-8004",
        user_id=renter.id,
        venue_id=v_stadium.id,
        renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
        starts_at=past_4,
        ends_at=past_4 + timedelta(hours=3),
        status=BookingStatus.REJECTED.value,
        total_paise=1_500_000,
        attendees=600,
        event_details={"title": "Drone Expo Rejected"},
    )
    seeded_db.add_all([b_morning, blk, b_robotics, b_comp1, b_comp2, b_canc, b_rej])
    await seeded_db.flush()

    seeded_db.add_all(
        [
            Approval(
                id=new_uuid7(),
                booking_id=b_rej.id,
                step_order=1,
                required_role="principal",
                decision="reject",
                reason="Indoor drone flight permit missing",
            ),
            Document(
                id=new_uuid7(),
                user_id=renter.id,
                booking_id=b_robotics.id,
                kind=DocumentKind.ORG_LETTER.value,
                filename="ieee_robotics_letter.pdf",
                storage_key="private-docs/ieee_robotics_letter.pdf",
                mime="application/pdf",
                size=42_000,
                status=DocumentStatus.VERIFIED.value,
            ),
        ]
    )
    await seeded_db.commit()

    p_headers = await _staff_headers(api_client)

    # 1. Free slots query for Indoor Stadium on target_day
    free_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={
            "query": "When is Indoor Stadium free for an internal college event?",
            "date": target_day.isoformat(),
            "venue_id": str(v_stadium.id),
        },
        headers=p_headers,
    )
    assert free_resp.status_code == 200
    f_data = free_resp.json()
    assert f_data["source"] == "rules"
    windows = [w["window"] for w in f_data["verified_facts"]["free_windows"]]
    # Busy: 08:30-12:30 (buffer) and 14:00-16:00 -> real free gaps: 12:30-14:00 and 16:00-20:00
    assert "12:30–14:00 IST" in windows
    assert "16:00–20:00 IST" in windows
    assert any(b["kind"] == "slot_list" for b in f_data["blocks"])
    assert any("/calendar" in a["route"] for a in f_data["actions"])

    # 2. Booking verification + automatic checks + documents + requester profile
    book_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={"query": "Should I approve the Robotics Workshop booking? Check documents and conflicts."},
        headers=p_headers,
    )
    assert book_resp.status_code == 200
    b_data = book_resp.json()
    booking_fact = b_data["verified_facts"]["booking"]
    assert booking_fact is not None
    assert booking_fact["reference"] == "VH-2026-8102"
    assert booking_fact["event_details"]["title"] == "Robotics Workshop"
    assert booking_fact["needs_principal"] is True
    assert len(booking_fact["automatic_checks"]) == 9
    assert booking_fact["documents"][0]["filename"] == "ieee_robotics_letter.pdf"
    assert booking_fact["documents"][0]["status"] == "verified"
    assert any(a["route"] == f"/requests/{b_robotics.id}" for a in b_data["actions"])
    assert any(b["kind"] == "profile_card" for b in b_data["blocks"])

    # 3. User track record query ("How is this user?" with user_id AND by name)
    user_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={"query": "How is this user? Is Priya Nair reliable?", "user_id": str(renter.id)},
        headers=p_headers,
    )
    assert user_resp.status_code == 200
    u_data = user_resp.json()
    rec = u_data["verified_facts"]["user_track_record"]
    assert rec is not None
    assert rec["name"] == "Priya Nair"
    assert rec["is_verified"] is True
    assert rec["is_blocked"] is False
    assert rec["total_bookings"] == 6
    assert rec["completed"] == 2
    assert rec["confirmed"] == 1
    assert rec["pending"] == 1
    assert rec["cancelled"] == 1
    assert rec["rejected"] == 1
    assert rec["total_spend_paise"] == 3_500_000  # 2,000,000 + 800,000 + 700,000
    reasons_joined = " | ".join(rec["cancellation_or_rejection_reasons"])
    assert "Sponsor rescheduled keynote speaker" in reasons_joined
    assert "Indoor drone flight permit missing" in reasons_joined

    # 4. Groq LLM grounded response + hallucinated booking ref fallback
    fake_adapters.registry.llm = _ScriptedStaffLLM(  # type: ignore[misc]
        reply=(
            "<think>checking facts</think>\n"
            "### Summary\nBooking VH-2026-8102 (Robotics Workshop) passes time conflict and capacity checks.\n\n"
            "### Next Steps\n- Review VH-2026-8102 in requests."
        )
    )
    llm_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={"query": "Should I approve VH-2026-8102?", "booking_id": str(b_robotics.id)},
        headers=p_headers,
    )
    assert llm_resp.status_code == 200
    assert llm_resp.json()["source"] == "llm"
    assert "<think>" not in llm_resp.json()["formatted_answer"]

    fake_adapters.registry.llm = _ScriptedStaffLLM(  # type: ignore[misc]
        reply="### Summary\nFake booking VH-9999-9999 conflicts with everything."
    )
    halluc_resp = await api_client.post(
        "/api/v1/staff/ai/ask",
        json={"query": "Should I approve VH-2026-8102?", "booking_id": str(b_robotics.id)},
        headers=p_headers,
    )
    assert halluc_resp.status_code == 200
    assert halluc_resp.json()["source"] == "rules"
    assert "VH-9999-9999" not in halluc_resp.json()["formatted_answer"]


async def test_staff_ai_summarize_day_and_month(
    api_client: AsyncClient,
    seeded_db: AsyncSession,
) -> None:
    target_day = (datetime.now(IST) + timedelta(days=7)).date()
    if target_day.weekday() == 6:
        target_day = target_day + timedelta(days=1)

    v_aud = Venue(
        id=new_uuid7(),
        slug="main-auditorium",
        name="Main Auditorium",
        category="auditorium",
        description="Flagship auditorium.",
        capacity=1000,
        location_text="Main Block",
        booking_mode=BookingMode.REQUEST.value,
        status=VenueStatus.ACTIVE.value,
        hours={
            d: {"open": "08:00", "close": "20:00", "closed": False}
            for d in ("mon", "tue", "wed", "thu", "fri", "sat")
        },
    )
    v_board = Venue(
        id=new_uuid7(),
        slug="board-room",
        name="Board Room",
        category="conference",
        description="Executive board room.",
        capacity=24,
        location_text="Admin Block",
        booking_mode=BookingMode.INSTANT.value,
        status=VenueStatus.ACTIVE.value,
        hours={
            d: {"open": "08:00", "close": "20:00", "closed": False}
            for d in ("mon", "tue", "wed", "thu", "fri", "sat")
        },
    )
    renter = User(
        id=new_uuid7(),
        name="Department Coordinator",
        email="coord@sjbit.edu.in",
        auth_providers=["password"],
        password_hash=hash_password("TestPass@123"),
        role_type=UserRoleType.RENTER.value,
        renter_type=RenterType.EXTERNAL_INDIVIDUAL.value,
        is_verified=True,
    )
    seeded_db.add_all([v_aud, v_board, renter])
    await seeded_db.flush()

    b1_s = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 9, 0, tzinfo=IST))
    b1_e = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 12, 0, tzinfo=IST))
    b2_s = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 14, 0, tzinfo=IST))
    b2_e = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 17, 0, tzinfo=IST))
    blk_s = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 10, 0, tzinfo=IST))
    blk_e = ensure_utc(datetime(target_day.year, target_day.month, target_day.day, 12, 0, tzinfo=IST))

    seeded_db.add_all(
        [
            Booking(
                id=new_uuid7(),
                reference="VH-2026-9101",
                user_id=renter.id,
                venue_id=v_aud.id,
                renter_type=RenterCategory.INTERNAL.value,
                starts_at=b1_s,
                ends_at=b1_e,
                status=BookingStatus.CONFIRMED.value,
                is_internal=True,
                total_paise=0,
                attendees=500,
                event_details={"title": "Principal's Town Hall"},
            ),
            Booking(
                id=new_uuid7(),
                reference="VH-2026-9102",
                user_id=renter.id,
                venue_id=v_aud.id,
                renter_type=RenterCategory.EXTERNAL_ORGANISATION.value,
                starts_at=b2_s,
                ends_at=b2_e,
                status=BookingStatus.REQUESTED.value,
                is_internal=False,
                total_paise=3_000_000,
                attendees=400,
                event_details={"title": "External Tech Summit"},
            ),
            Block(
                id=new_uuid7(),
                venue_id=v_board.id,
                range=build_pg_tstzrange(blk_s, blk_e, buffer_minutes=0),
                reason="institute",
                title="Governing Council Meet",
                is_active=True,
            ),
        ]
    )
    await seeded_db.commit()

    # Super Admin also holds bookings.view
    s_headers = await _staff_headers(
        api_client, email="super@sjbit.edu.in", password="SjbSuper@2026!"
    )

    # 1. Day summary
    day_resp = await api_client.post(
        "/api/v1/staff/ai/summarize",
        json={"scope": "day", "date": target_day.isoformat()},
        headers=s_headers,
    )
    assert day_resp.status_code == 200
    d_json = day_resp.json()
    assert d_json["scope"] == "day"
    assert d_json["period_label"] == target_day.isoformat()
    hl = d_json["day_highlights"]
    assert hl["total_events"] == 2
    assert hl["confirmed"] == 1
    assert hl["pending"] == 1
    assert hl["internal"] == 1
    assert hl["blocks"] == 1
    assert hl["free_venues_or_days"] == 2
    assert hl["total_attendees"] == 900
    block_kinds = [b["kind"] for b in d_json["blocks"]]
    assert "metrics" in block_kinds
    assert "summary" in block_kinds
    assert "slot_list" in block_kinds
    assert "bullets" in block_kinds

    # 2. Month summary
    month_str = target_day.strftime("%Y-%m")
    month_resp = await api_client.post(
        "/api/v1/staff/ai/summarize",
        json={"scope": "month", "month": month_str},
        headers=s_headers,
    )
    assert month_resp.status_code == 200
    m_json = month_resp.json()
    assert m_json["scope"] == "month"
    assert m_json["period_label"] == month_str
    m_hl = m_json["day_highlights"]
    assert m_hl["total_events"] >= 2
    assert m_hl["blocks"] >= 1
    assert m_hl["free_venues_or_days"] >= 1
    assert m_hl["total_attendees"] >= 900
