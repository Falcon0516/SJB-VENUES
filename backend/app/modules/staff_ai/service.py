"""Live DB-grounded Principal/Staff AI decision support and calendar summarizer."""

import asyncio
import calendar
import json
import re
import uuid
from collections import defaultdict
from datetime import date as date_type
from datetime import datetime, time, timedelta
from typing import Any, Literal

from redis.asyncio import Redis
from sqlalchemy import and_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.llm import LLMAdapter, NoneLLMAdapter, strip_think_blocks
from app.adapters.registry import AdapterRegistry
from app.core.enums import BookingStatus
from app.core.logging import get_logger
from app.core.models.auth import Profile, User
from app.core.models.bookings import Approval, Block, Booking, BookingEvent
from app.core.models.venues import Venue
from app.core.money import format_inr
from app.core.time import IST, ensure_utc, format_ist_display, to_ist, utc_now
from app.modules.approvals import checks as auto_checks
from app.modules.approvals import repository as approvals_repo
from app.modules.availability import repository as avail_repo
from app.modules.customiser.llm_parser import (
    check_and_reserve_budget,
    estimate_llm_cost_paise,
    record_llm_usage,
)
from app.modules.customiser.redaction import neutralize_prompt_injection
from app.modules.customiser.rules_parser import extract_venue_name_mentions, parse_with_rules
from app.modules.rbac.deps import StaffContext
from app.modules.settings import service as settings_service
from app.modules.staff_ai.formatter import AiFormattedBlock, structure_markdown_to_blocks
from app.modules.staff_ai.schemas import (
    StaffAiAskRequest,
    StaffAiAskResponse,
    StaffAiSummarizeRequest,
    StaffAiSummarizeResponse,
)

logger = get_logger("app.modules.staff_ai.service")

_PENDING_BOOKING_STATUSES: frozenset[str] = frozenset(
    {
        BookingStatus.REQUESTED.value,
        BookingStatus.UNDER_REVIEW.value,
        BookingStatus.NEEDS_CHANGES.value,
        BookingStatus.APPROVED.value,
        BookingStatus.PAYMENT_PENDING.value,
    }
)

_BOOKING_REF_RE = re.compile(r"\b(?:VH|SJB|BK)-[A-Z0-9-]{3,20}\b", re.IGNORECASE)
_EMAIL_RE = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b")
_STOPWORDS: frozenset[str] = frozenset(
    {
        "a",
        "an",
        "and",
        "approve",
        "are",
        "at",
        "available",
        "booking",
        "bookings",
        "can",
        "check",
        "college",
        "could",
        "date",
        "details",
        "do",
        "event",
        "events",
        "for",
        "free",
        "from",
        "how",
        "i",
        "in",
        "internal",
        "is",
        "it",
        "me",
        "my",
        "need",
        "of",
        "on",
        "or",
        "please",
        "principal",
        "record",
        "reliable",
        "request",
        "requested",
        "requester",
        "review",
        "schedule",
        "should",
        "slot",
        "slots",
        "status",
        "tell",
        "the",
        "this",
        "to",
        "track",
        "user",
        "venue",
        "venues",
        "what",
        "when",
        "which",
        "who",
        "with",
        "would",
    }
)


def _tokenize_meaningful(text: str) -> set[str]:
    tokens = {tok.lower() for tok in re.findall(r"[A-Za-z0-9]{3,}", text)}
    return {t for t in tokens if t not in _STOPWORDS}


def _parse_hhmm(raw: str, fallback: time) -> time:
    try:
        hh, mm = map(int, raw.strip().split(":", 1))
        return time(hh, mm)
    except Exception:
        return fallback


def _day_operating_windows_ist(
    venue: Venue,
    day_ist: date_type,
    default_hours: dict[str, Any],
) -> list[tuple[datetime, datetime]]:
    hours_cfg = venue.hours or default_hours or {}
    day_key = day_ist.strftime("%a").lower()[:3]
    day_cfg = hours_cfg.get(day_key)
    if isinstance(day_cfg, dict):
        if day_cfg.get("closed") is True:
            return []
        raw_ranges = day_cfg.get("ranges")
        if isinstance(raw_ranges, list) and raw_ranges:
            windows: list[tuple[datetime, datetime]] = []
            for r in raw_ranges:
                if not isinstance(r, dict):
                    continue
                t_open = _parse_hhmm(str(r.get("open", "08:00")), time(8, 0))
                t_close = _parse_hhmm(str(r.get("close", "20:00")), time(20, 0))
                if t_close > t_open:
                    windows.append(
                        (
                            datetime(day_ist.year, day_ist.month, day_ist.day, t_open.hour, t_open.minute, tzinfo=IST),
                            datetime(day_ist.year, day_ist.month, day_ist.day, t_close.hour, t_close.minute, tzinfo=IST),
                        )
                    )
            if windows:
                return windows
        t_open = _parse_hhmm(str(day_cfg.get("open", "08:00")), time(8, 0))
        t_close = _parse_hhmm(str(day_cfg.get("close", "20:00")), time(20, 0))
        if t_close > t_open:
            return [
                (
                    datetime(day_ist.year, day_ist.month, day_ist.day, t_open.hour, t_open.minute, tzinfo=IST),
                    datetime(day_ist.year, day_ist.month, day_ist.day, t_close.hour, t_close.minute, tzinfo=IST),
                )
            ]
        return []
    return [
        (
            datetime(day_ist.year, day_ist.month, day_ist.day, 8, 0, tzinfo=IST),
            datetime(day_ist.year, day_ist.month, day_ist.day, 20, 0, tzinfo=IST),
        )
    ]


def _merge_intervals(intervals: list[tuple[datetime, datetime]]) -> list[tuple[datetime, datetime]]:
    if not intervals:
        return []
    ordered = sorted(intervals, key=lambda item: (item[0], item[1]))
    merged: list[tuple[datetime, datetime]] = [ordered[0]]
    for start, end in ordered[1:]:
        prev_start, prev_end = merged[-1]
        if start <= prev_end:
            merged[-1] = (prev_start, max(prev_end, end))
        else:
            merged.append((start, end))
    return merged


def _subtract_busy_from_open(
    open_windows: list[tuple[datetime, datetime]],
    busy_windows: list[tuple[datetime, datetime]],
    *,
    min_gap_minutes: int = 60,
) -> list[tuple[datetime, datetime]]:
    if not open_windows:
        return []
    merged_busy = _merge_intervals(busy_windows)
    free_slots: list[tuple[datetime, datetime]] = []

    for op_start, op_end in open_windows:
        cursor = op_start
        for b_start, b_end in merged_busy:
            if b_end <= cursor:
                continue
            if b_start >= op_end:
                break
            if b_start > cursor:
                gap_end = min(b_start, op_end)
                if (gap_end - cursor).total_seconds() >= min_gap_minutes * 60:
                    free_slots.append((cursor, gap_end))
            cursor = max(cursor, min(b_end, op_end))
        if cursor < op_end and (op_end - cursor).total_seconds() >= min_gap_minutes * 60:
            free_slots.append((cursor, op_end))
    return free_slots


def _compute_free_windows_for_days(
    *,
    venues: list[Venue],
    days_ist: list[date_type],
    booking_rows: list[tuple[Booking, str, str]],
    block_rows: list[tuple[Block, str]],
    default_hours: dict[str, Any],
    min_gap_minutes: int = 60,
) -> list[dict[str, Any]]:
    busy_by_venue: dict[uuid.UUID, list[tuple[datetime, datetime]]] = defaultdict(list)
    for booking, _v_name, _u_name in booking_rows:
        b_start = to_ist(ensure_utc(booking.starts_at) - timedelta(minutes=booking.buffer_minutes))
        b_end = to_ist(ensure_utc(booking.ends_at) + timedelta(minutes=booking.buffer_minutes))
        busy_by_venue[booking.venue_id].append((b_start, b_end))
    for blk, _v_name in block_rows:
        if blk.range.lower is not None and blk.range.upper is not None:
            busy_by_venue[blk.venue_id].append(
                (to_ist(ensure_utc(blk.range.lower)), to_ist(ensure_utc(blk.range.upper)))
            )

    windows: list[dict[str, Any]] = []
    for day in days_ist:
        for venue in venues:
            open_wins = _day_operating_windows_ist(venue, day, default_hours)
            if not open_wins:
                continue
            free_wins = _subtract_busy_from_open(
                open_wins,
                busy_by_venue.get(venue.id, []),
                min_gap_minutes=min_gap_minutes,
            )
            for g_start, g_end in free_wins:
                hours = round((g_end - g_start).total_seconds() / 3600.0, 1)
                windows.append(
                    {
                        "venue_id": str(venue.id),
                        "venue_name": venue.name,
                        "venue_slug": venue.slug,
                        "capacity": venue.capacity,
                        "date": day.isoformat(),
                        "start": g_start.strftime("%H:%M"),
                        "end": g_end.strftime("%H:%M"),
                        "window": f"{g_start.strftime('%H:%M')}–{g_end.strftime('%H:%M')} IST",
                        "hours": hours,
                    }
                )
    return windows


async def _resolve_effective_venues(
    db: AsyncSession,
    *,
    staff: StaffContext,
    venue_id: uuid.UUID | None,
) -> tuple[list[uuid.UUID] | None, list[Venue]]:
    effective_ids: list[uuid.UUID] | None = None
    if staff.assigned_venue_ids is not None:
        if venue_id is not None:
            staff.assert_venue_access(venue_id)
            effective_ids = [venue_id]
        else:
            effective_ids = list(staff.assigned_venue_ids)
    elif venue_id is not None:
        effective_ids = [venue_id]

    venues = await avail_repo.list_venues_for_search(db, venue_ids=effective_ids)
    return effective_ids, venues


async def _resolve_target_booking(
    db: AsyncSession,
    *,
    staff: StaffContext,
    payload: StaffAiAskRequest,
    safe_query: str,
    target_date: date_type | None,
) -> tuple[Booking, Venue, User, Profile | None] | None:
    if payload.booking_id is not None:
        loaded = await approvals_repo.get_booking_with_relations(db, payload.booking_id)
        if loaded is not None:
            staff.assert_venue_access(loaded[1].id)
            return loaded
        return None

    ref_match = _BOOKING_REF_RE.search(safe_query)
    if ref_match:
        ref_str = ref_match.group(0).upper()
        stmt = (
            select(Booking, Venue, User, Profile)
            .join(Venue, Venue.id == Booking.venue_id)
            .join(User, User.id == Booking.user_id)
            .outerjoin(Profile, Profile.user_id == User.id)
            .where(Booking.reference == ref_str)
        )
        row = (await db.execute(stmt)).first()
        if row is not None:
            staff.assert_venue_access(row[1].id)
            return row[0], row[1], row[2], row[3]

    query_tokens = _tokenize_meaningful(safe_query)
    if not query_tokens and not any(
        k in safe_query.lower() for k in ("approve", "booking", "request", "document", "conflict")
    ):
        return None

    stmt = (
        select(Booking, Venue, User, Profile)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .outerjoin(Profile, Profile.user_id == User.id)
        .order_by(Booking.created_at.desc())
        .limit(150)
    )
    if staff.assigned_venue_ids is not None:
        stmt = stmt.where(Booking.venue_id.in_(staff.assigned_venue_ids))
    if payload.venue_id is not None:
        stmt = stmt.where(Booking.venue_id == payload.venue_id)
    if payload.user_id is not None:
        stmt = stmt.where(Booking.user_id == payload.user_id)

    rows = (await db.execute(stmt)).all()
    best_row: tuple[Booking, Venue, User, Profile | None] | None = None
    best_score = 0

    for row in rows:
        b, v, u, p = row[0], row[1], row[2], row[3]
        details = b.event_details or {}
        title = str(details.get("title") or "")
        purpose = str(details.get("purpose") or "")
        event_type = str(details.get("event_type") or "")
        billing_name = str(details.get("billing_name") or "")
        event_text = f"{title} {purpose} {event_type} {billing_name}".strip()
        event_tokens = _tokenize_meaningful(event_text)
        user_tokens = _tokenize_meaningful(
            f"{u.name} {(p.organisation if p else '') or ''}"
        )
        venue_tokens = _tokenize_meaningful(v.name)

        score = 0
        event_overlap = len(query_tokens & event_tokens)
        user_overlap = len(query_tokens & user_tokens)
        venue_overlap = len(query_tokens & venue_tokens)

        if b.reference and b.reference.lower() in safe_query.lower():
            score += 100
        score += event_overlap * 20
        score += user_overlap * 12
        score += venue_overlap * 8
        if target_date is not None and to_ist(b.starts_at).date() == target_date:
            score += 10

        # Require actual event/reference/user signal unless booking/request intent + venue/date match
        has_event_or_ref = (event_overlap >= 1) or (
            b.reference and b.reference.lower() in safe_query.lower()
        )
        asks_about_booking = any(
            kw in safe_query.lower()
            for kw in ("booking", "request", "approve", "approval", "document")
        )
        if score > best_score and (
            has_event_or_ref
            or (asks_about_booking and (venue_overlap >= 1 or user_overlap >= 1 or payload.user_id is not None))
        ):
            best_score = score
            best_row = (b, v, u, p)

    return best_row


async def _resolve_target_user(
    db: AsyncSession,
    *,
    payload: StaffAiAskRequest,
    safe_query: str,
    matched_booking: tuple[Booking, Venue, User, Profile | None] | None,
) -> tuple[User, Profile | None] | None:
    if payload.user_id is not None:
        stmt = (
            select(User, Profile)
            .outerjoin(Profile, Profile.user_id == User.id)
            .where(User.id == payload.user_id, User.archived_at.is_(None))
        )
        row = (await db.execute(stmt)).first()
        if row is not None:
            return row[0], row[1]

    if matched_booking is not None:
        return matched_booking[2], matched_booking[3]

    asks_user = any(
        phrase in safe_query.lower()
        for phrase in (
            "this user",
            "user",
            "requester",
            "renter",
            "track record",
            "reliable",
            "history",
            "who requested",
            "who booked",
            "organisation",
            "organization",
        )
    )
    email_m = _EMAIL_RE.search(safe_query)
    if email_m:
        stmt = (
            select(User, Profile)
            .outerjoin(Profile, Profile.user_id == User.id)
            .where(User.email.ilike(email_m.group(0)), User.archived_at.is_(None))
        )
        row = (await db.execute(stmt)).first()
        if row is not None:
            return row[0], row[1]

    tokens = _tokenize_meaningful(safe_query)
    if not tokens and not asks_user:
        return None

    stmt = (
        select(User, Profile)
        .outerjoin(Profile, Profile.user_id == User.id)
        .where(User.archived_at.is_(None))
        .order_by(User.created_at.desc())
        .limit(100)
    )
    rows = (await db.execute(stmt)).all()
    best: tuple[User, Profile | None] | None = None
    best_overlap = 0
    for u, p in rows:
        cand_tokens = _tokenize_meaningful(
            f"{u.name} {(p.organisation if p else '') or ''}"
        )
        overlap = len(tokens & cand_tokens)
        if overlap > best_overlap:
            best_overlap = overlap
            best = (u, p)

    if best is not None and best_overlap >= 1:
        return best
    return None


async def _compute_user_track_record(
    db: AsyncSession,
    *,
    user: User,
    profile: Profile | None,
) -> dict[str, Any]:
    rows = (
        await db.execute(
            select(Booking, Venue.name)
            .join(Venue, Venue.id == Booking.venue_id)
            .where(Booking.user_id == user.id)
            .order_by(Booking.starts_at.desc(), Booking.created_at.desc())
        )
    ).all()

    bookings = [(r[0], str(r[1])) for r in rows]
    total_bookings = len(bookings)
    completed = sum(1 for b, _ in bookings if b.status == BookingStatus.COMPLETED.value)
    confirmed = sum(1 for b, _ in bookings if b.status == BookingStatus.CONFIRMED.value)
    pending = sum(1 for b, _ in bookings if b.status in _PENDING_BOOKING_STATUSES)
    cancelled = sum(1 for b, _ in bookings if b.status == BookingStatus.CANCELLED.value)
    rejected = sum(1 for b, _ in bookings if b.status == BookingStatus.REJECTED.value)

    total_spend_paise = sum(
        int(b.total_paise)
        for b, _ in bookings
        if b.status in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}
    )

    recent_event_titles: list[dict[str, Any]] = []
    reasons: list[str] = []
    rejected_ids: list[uuid.UUID] = []

    for b, v_name in bookings:
        title = str((b.event_details or {}).get("title") or f"Booking {b.reference}")
        if len(recent_event_titles) < 8:
            recent_event_titles.append(
                {
                    "booking_id": str(b.id),
                    "reference": b.reference,
                    "title": title,
                    "venue_name": v_name,
                    "status": b.status,
                    "date": to_ist(b.starts_at).date().isoformat(),
                }
            )
        if b.cancellation_reason:
            reasons.append(f"{b.reference} (cancelled): {b.cancellation_reason}")
        if b.status == BookingStatus.REJECTED.value:
            rejected_ids.append(b.id)

    if rejected_ids:
        app_rows = (
            await db.execute(
                select(Approval.booking_id, Approval.reason).where(
                    Approval.booking_id.in_(rejected_ids),
                    Approval.decision == "reject",
                    Approval.reason.is_not(None),
                )
            )
        ).all()
        ref_by_id = {b.id: b.reference for b, _ in bookings}
        seen_rej: set[uuid.UUID] = set()
        for bid, reason in app_rows:
            if reason and bid not in seen_rej:
                seen_rej.add(bid)
                reasons.append(f"{ref_by_id.get(bid, bid)} (rejected): {reason}")

        missing_ids = [bid for bid in rejected_ids if bid not in seen_rej]
        if missing_ids:
            ev_rows = (
                await db.execute(
                    select(BookingEvent.booking_id, BookingEvent.note).where(
                        BookingEvent.booking_id.in_(missing_ids),
                        BookingEvent.type == "rejected",
                        BookingEvent.note.is_not(None),
                    )
                )
            ).all()
            for bid, note in ev_rows:
                if note and bid not in seen_rej:
                    seen_rej.add(bid)
                    reasons.append(f"{ref_by_id.get(bid, bid)} (rejected): {note}")

    return {
        "user_id": str(user.id),
        "name": user.name,
        "email": user.email,
        "phone": user.phone,
        "renter_type": user.renter_type,
        "is_verified": bool(user.is_verified),
        "is_blocked": bool(user.is_blocked),
        "organisation": profile.organisation if profile else None,
        "gstin": profile.gstin if profile else None,
        "total_bookings": total_bookings,
        "completed": completed,
        "confirmed": confirmed,
        "pending": pending,
        "cancelled": cancelled,
        "rejected": rejected,
        "total_spend_paise": total_spend_paise,
        "total_spend_inr": format_inr(total_spend_paise),
        "recent_event_titles": recent_event_titles,
        "cancellation_or_rejection_reasons": reasons,
    }


def _validate_staff_llm_answer(text: str, *, verified_refs: set[str]) -> bool:
    cleaned = strip_think_blocks(text).strip()
    if len(cleaned) < 20 or len(cleaned) > 5000:
        return False
    if cleaned.startswith("{") or cleaned.startswith("["):
        return False
    lowered = cleaned.lower()
    if any(bad in lowered for bad in ("traceback", "system prompt", "select * from")):
        return False
    for m in _BOOKING_REF_RE.finditer(cleaned):
        if verified_refs and m.group(0).upper() not in verified_refs:
            return False
    return True


async def _call_staff_llm_with_fallback(
    *,
    adapter: LLMAdapter,
    redis: Redis,
    ai_enabled: bool,
    monthly_budget_paise: int,
    system_prompt: str,
    user_prompt: str,
    deterministic_fallback: str,
    verified_refs: set[str],
    max_tokens: int = 650,
) -> tuple[str, Literal["llm", "rules"]]:
    if not ai_enabled or isinstance(adapter, NoneLLMAdapter):
        return deterministic_fallback, "rules"
    if not await check_and_reserve_budget(redis, monthly_budget_paise=monthly_budget_paise):
        return deterministic_fallback, "rules"
    try:
        resp = await asyncio.wait_for(
            adapter.complete(
                system_prompt=system_prompt,
                user_prompt=user_prompt,
                max_tokens=max_tokens,
            ),
            timeout=10.0,
        )
    except Exception as exc:
        logger.warning("staff_ai_llm_failed", error=str(exc))
        return deterministic_fallback, "rules"

    if resp is None:
        return deterministic_fallback, "rules"

    cost_paise = estimate_llm_cost_paise(resp)
    if cost_paise > 0:
        await record_llm_usage(
            redis,
            cost_paise=cost_paise,
            monthly_budget_paise=monthly_budget_paise,
        )

    cleaned = strip_think_blocks(resp.text)
    if _validate_staff_llm_answer(cleaned, verified_refs=verified_refs):
        return cleaned, "llm"
    return deterministic_fallback, "rules"


def _build_deterministic_staff_ask_markdown(
    *,
    query: str,
    verified_facts: dict[str, Any],
) -> str:
    _ = query
    lines: list[str] = ["### Summary"]
    booking = verified_facts.get("booking")
    user_rec = verified_facts.get("user_track_record")
    free_windows: list[dict[str, Any]] = verified_facts.get("free_windows") or []
    window_start = verified_facts.get("window_start")
    window_end = verified_facts.get("window_end")

    summary_parts: list[str] = []
    if booking:
        title = (booking.get("event_details") or {}).get("title") or booking["reference"]
        summary_parts.append(
            f"Booking **{booking['reference']}** (**{title}**) for **{booking['venue_name']}** "
            f"on **{booking['starts_at_ist']}** is currently **{booking['status'].replace('_', ' ')}** "
            f"({booking['attendees']:,} attendees · {booking['total_inr']})."
        )
    if user_rec:
        summary_parts.append(
            f"Requester **{user_rec['name']}** "
            f"({'Verified' if user_rec['is_verified'] else 'Unverified'}"
            f"{', Blocked' if user_rec['is_blocked'] else ''}) has **{user_rec['total_bookings']}** total booking(s): "
            f"{user_rec['completed']} completed, {user_rec['confirmed']} confirmed, "
            f"{user_rec['cancelled']} cancelled, {user_rec['rejected']} rejected "
            f"(confirmed/completed spend {user_rec['total_spend_inr']})."
        )
    if free_windows:
        summary_parts.append(
            f"Found **{len(free_windows)}** verified open slot window(s) between **{window_start}** and **{window_end}**."
        )
    elif not booking and not user_rec:
        summary_parts.append(
            f"No open slots (>= 60 min) were found between **{window_start}** and **{window_end}** for the selected scope."
        )

    lines.append(" ".join(summary_parts))

    if booking:
        lines.append("")
        lines.append("### Booking & Verification Checks")
        details = booking.get("event_details") or {}
        if details.get("purpose"):
            lines.append(f"- **Purpose:** {details['purpose']}")
        if details.get("layout"):
            lines.append(f"- **Layout:** {details['layout']}")
        lines.append(
            f"- **Principal Escalation:** {'Required' if booking.get('needs_principal') else 'Not flagged'}"
        )
        for chk in booking.get("automatic_checks") or []:
            lines.append(
                f"- **{chk['title']} ({chk['status'].upper()}):** {chk['explanation']}"
            )
        docs = booking.get("documents") or []
        if docs:
            doc_str = ", ".join(f"{d['filename']} ({d['status']})" for d in docs)
            lines.append(f"- **Documents:** {doc_str}")
        else:
            lines.append("- **Documents:** No uploaded booking documents.")

    if user_rec:
        lines.append("")
        lines.append("### Requester Track Record")
        lines.append(
            f"- **Account:** {user_rec['name']} ({user_rec.get('email') or 'no email'}) · "
            f"{'Verified' if user_rec['is_verified'] else 'Pending verification'}"
            f"{' · BLOCKED' if user_rec['is_blocked'] else ''}"
        )
        if user_rec.get("organisation"):
            lines.append(f"- **Organisation:** {user_rec['organisation']}")
        lines.append(
            f"- **Counts:** {user_rec['total_bookings']} total · {user_rec['completed']} completed · "
            f"{user_rec['confirmed']} confirmed · {user_rec['pending']} pending · "
            f"{user_rec['cancelled']} cancelled · {user_rec['rejected']} rejected"
        )
        lines.append(f"- **Total Spend (Confirmed/Completed):** {user_rec['total_spend_inr']}")
        if user_rec.get("recent_event_titles"):
            recent_str = "; ".join(
                f"{ev['title']} ({ev['date']}, {ev['status']})"
                for ev in user_rec["recent_event_titles"][:4]
            )
            lines.append(f"- **Recent Events:** {recent_str}")
        if user_rec.get("cancellation_or_rejection_reasons"):
            lines.append(
                f"- **Cancellation / Rejection Notes:** {' | '.join(user_rec['cancellation_or_rejection_reasons'])}"
            )

    if free_windows:
        lines.append("")
        lines.append("### Available Free Windows")
        for win in free_windows[:10]:
            lines.append(
                f"- **{win['venue_name']} ({win['date']}):** {win['window']} ({win['hours']}h free)"
            )

    return "\n".join(lines)


def _build_staff_ask_extra_blocks(
    *,
    verified_facts: dict[str, Any],
    actions: list[dict[str, str]],
) -> list[AiFormattedBlock]:
    extra: list[AiFormattedBlock] = []
    booking = verified_facts.get("booking")
    user_rec = verified_facts.get("user_track_record")
    free_windows: list[dict[str, Any]] = verified_facts.get("free_windows") or []

    metric_items: list[dict[str, Any]] = []
    if booking:
        st = str(booking["status"])
        tone = (
            "green"
            if st in {"confirmed", "completed", "approved"}
            else ("red" if st in {"rejected", "cancelled"} else "amber")
        )
        metric_items.extend(
            [
                {"label": "Reference", "value": booking["reference"], "tone": "navy"},
                {"label": "Status", "value": st.replace("_", " ").title(), "tone": tone},
                {"label": "Attendees", "value": f"{int(booking['attendees']):,}", "tone": "navy"},
                {"label": "Total", "value": booking["total_inr"], "tone": "navy"},
            ]
        )
    elif user_rec:
        metric_items.extend(
            [
                {"label": "Total Bookings", "value": str(user_rec["total_bookings"]), "tone": "navy"},
                {"label": "Completed", "value": str(user_rec["completed"]), "tone": "green"},
                {"label": "Cancelled/Rejected", "value": str(user_rec["cancelled"] + user_rec["rejected"]), "tone": "amber" if (user_rec["cancelled"] + user_rec["rejected"]) > 0 else "green"},
                {"label": "Total Spend", "value": user_rec["total_spend_inr"], "tone": "navy"},
            ]
        )
    elif free_windows:
        unique_venues = len({w["venue_id"] for w in free_windows})
        metric_items.extend(
            [
                {"label": "Open Windows", "value": str(len(free_windows)), "tone": "green"},
                {"label": "Venues With Slots", "value": str(unique_venues), "tone": "navy"},
                {"label": "Window", "value": f"{verified_facts.get('window_start')} to {verified_facts.get('window_end')}", "tone": "navy"},
            ]
        )

    if metric_items:
        extra.append(
            AiFormattedBlock(
                kind="metrics",
                title="Live Verification Metrics",
                items=metric_items,
            )
        )

    if user_rec:
        profile_items: list[dict[str, Any]] = [
            {
                "label": "Requester",
                "value": user_rec["name"],
                "badge": "Blocked" if user_rec["is_blocked"] else ("Verified" if user_rec["is_verified"] else "Unverified"),
                "tone": "red" if user_rec["is_blocked"] else ("green" if user_rec["is_verified"] else "amber"),
            },
            {
                "label": "History",
                "value": f"{user_rec['completed']} completed · {user_rec['confirmed']} confirmed · {user_rec['pending']} pending",
                "detail": f"{user_rec['cancelled']} cancelled, {user_rec['rejected']} rejected · Spend {user_rec['total_spend_inr']}",
                "tone": "navy",
            },
        ]
        if user_rec.get("organisation"):
            profile_items.append({"label": "Organisation", "value": user_rec["organisation"], "tone": "navy"})
        if user_rec.get("recent_event_titles"):
            profile_items.append(
                {
                    "label": "Recent Events",
                    "detail": ", ".join(ev["title"] for ev in user_rec["recent_event_titles"][:4]),
                }
            )
        if user_rec.get("cancellation_or_rejection_reasons"):
            profile_items.append(
                {
                    "label": "Flags / Notes",
                    "detail": "; ".join(user_rec["cancellation_or_rejection_reasons"][:3]),
                    "tone": "amber",
                }
            )
        extra.append(
            AiFormattedBlock(
                kind="profile_card",
                title="Verified Requester Profile",
                badges=["Verified" if user_rec["is_verified"] else "Unverified"],
                items=profile_items,
            )
        )

    if free_windows:
        slot_items = [
            {
                "label": w["venue_name"],
                "venue": w["venue_name"],
                "window": w["window"],
                "value": w["window"],
                "detail": f"{w['date']} · {w['hours']}h open · Cap {w['capacity']:,}",
                "badge": "Free",
                "tone": "green",
            }
            for w in free_windows[:12]
        ]
        extra.append(
            AiFormattedBlock(
                kind="slot_list",
                title="Verified Free Time Windows (IST)",
                items=slot_items,
            )
        )

    if actions:
        extra.append(
            AiFormattedBlock(
                kind="actions",
                title="Recommended Actions",
                items=[{**a, "tone": "navy"} for a in actions],
            )
        )
    return extra


async def ask_staff_ai(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    payload: StaffAiAskRequest,
) -> StaffAiAskResponse:
    """Answer Principal/Staff questions strictly grounded in live PostgreSQL records."""
    safe_query = neutralize_prompt_injection(payload.query.strip())
    effective_ids, venues = await _resolve_effective_venues(
        db, staff=staff, venue_id=payload.venue_id
    )
    now_ist = to_ist(utc_now())

    # Determine date range to inspect for free time slots
    parsed_q = parse_with_rules(safe_query, advance_window_days=365, min_lead_hours=0)
    q_date_str = (
        (parsed_q.fields.get("date_window") or {}).get("date")
        if isinstance(parsed_q.fields.get("date_window"), dict)
        else None
    )
    inferred_date = date_type.fromisoformat(q_date_str) if q_date_str else None

    days_ist: list[date_type] = []
    if payload.date is not None:
        days_ist = [payload.date]
        range_start_date = payload.date
    elif payload.month is not None:
        yr, mo = map(int, payload.month.split("-"))
        n_days = calendar.monthrange(yr, mo)[1]
        range_start_date = date_type(yr, mo, 1)
        days_ist = [range_start_date + timedelta(days=i) for i in range(min(14, n_days))]
    elif inferred_date is not None:
        range_start_date = inferred_date
        days_ist = [inferred_date + timedelta(days=i) for i in range(7)]
    else:
        range_start_date = now_ist.date()
        days_ist = [range_start_date + timedelta(days=i) for i in range(7)]

    range_start_ist = datetime(
        days_ist[0].year, days_ist[0].month, days_ist[0].day, 0, 0, 0, tzinfo=IST
    )
    last_day = days_ist[-1]
    range_end_ist = datetime(
        last_day.year, last_day.month, last_day.day, 23, 59, 59, tzinfo=IST
    ) + timedelta(seconds=1)

    booking_rows = await avail_repo.list_calendar_bookings(
        db,
        venue_ids=effective_ids,
        from_at=ensure_utc(range_start_ist),
        to_at=ensure_utc(range_end_ist),
    )
    block_rows = await avail_repo.list_calendar_blocks(
        db,
        venue_ids=effective_ids,
        from_at=ensure_utc(range_start_ist),
        to_at=ensure_utc(range_end_ist),
    )
    default_hours_raw = await settings_service.get_setting_value(
        db, redis, "booking.operating_hours_default"
    )
    default_hours = default_hours_raw if isinstance(default_hours_raw, dict) else {}

    # Prioritize mentioned venues first when showing free slots
    venue_tuples = [
        (v.name, v.slug, v.location_text, v.department_code) for v in venues
    ]
    mentioned_names = extract_venue_name_mentions(safe_query, venue_tuples)
    ordered_venues = list(venues)
    if mentioned_names:
        mentioned_set = {n.lower() for n in mentioned_names}
        matching_v = [v for v in venues if v.name.lower() in mentioned_set]
        if matching_v:
            ordered_venues = matching_v

    free_windows = _compute_free_windows_for_days(
        venues=ordered_venues,
        days_ist=days_ist,
        booking_rows=booking_rows,
        block_rows=block_rows,
        default_hours=default_hours,
    )

    matched_booking = await _resolve_target_booking(
        db,
        staff=staff,
        payload=payload,
        safe_query=safe_query,
        target_date=payload.date or inferred_date,
    )
    target_user_pair = await _resolve_target_user(
        db,
        payload=payload,
        safe_query=safe_query,
        matched_booking=matched_booking,
    )

    booking_fact: dict[str, Any] | None = None
    verified_refs: set[str] = set()
    actions: list[dict[str, str]] = []

    if matched_booking is not None:
        b, v, renter, profile = matched_booking
        checks = await auto_checks.run_automatic_checks(
            db, redis, booking=b, venue=v, renter=renter
        )
        docs = await approvals_repo.list_booking_documents(db, b.id, renter.id)
        b_date_ist = to_ist(b.starts_at).date().isoformat()
        details = b.event_details or {}
        verified_refs.add(b.reference.upper())
        booking_fact = {
            "id": str(b.id),
            "reference": b.reference,
            "status": b.status,
            "venue_id": str(v.id),
            "venue_name": v.name,
            "starts_at_ist": format_ist_display(b.starts_at),
            "ends_at_ist": format_ist_display(b.ends_at),
            "date_ist": b_date_ist,
            "attendees": int(b.attendees),
            "total_paise": int(b.total_paise),
            "total_inr": format_inr(int(b.total_paise)),
            "needs_principal": bool(b.needs_principal),
            "is_internal": bool(b.is_internal),
            "renter_id": str(renter.id),
            "renter_name": renter.name,
            "renter_email": renter.email,
            "organisation": profile.organisation if profile else None,
            "event_details": {
                "title": details.get("title"),
                "purpose": details.get("purpose"),
                "event_type": details.get("event_type"),
                "layout": details.get("layout"),
                "billing_name": details.get("billing_name"),
            },
            "automatic_checks": [
                {
                    "key": c.key,
                    "status": c.status,
                    "title": c.title,
                    "explanation": c.explanation,
                }
                for c in checks
            ],
            "documents": [
                {
                    "id": str(d.id),
                    "kind": d.kind,
                    "filename": d.filename,
                    "status": d.status,
                    "rejection_reason": d.rejection_reason,
                }
                for d in docs
            ],
        }
        actions.append(
            {
                "label": f"Review {b.reference}",
                "route": f"/requests/{b.id}",
            }
        )
        actions.append(
            {
                "label": f"Open {v.name} calendar",
                "route": f"/calendar?venue={v.id}&date={b_date_ist}",
            }
        )

    user_track_record: dict[str, Any] | None = None
    if target_user_pair is not None:
        u_obj, p_obj = target_user_pair
        user_track_record = await _compute_user_track_record(
            db, user=u_obj, profile=p_obj
        )
        for ev in user_track_record.get("recent_event_titles") or []:
            if ev.get("reference"):
                verified_refs.add(str(ev["reference"]).upper())

    if not actions and ordered_venues:
        primary_v = ordered_venues[0]
        actions.append(
            {
                "label": f"Open {primary_v.name} calendar",
                "route": f"/calendar?venue={primary_v.id}&date={range_start_date.isoformat()}",
            }
        )
        actions.append(
            {
                "label": "Create internal event",
                "route": f"/calendar?venue={primary_v.id}&date={range_start_date.isoformat()}&action=internal",
            }
        )

    verified_facts: dict[str, Any] = {
        "window_start": days_ist[0].isoformat(),
        "window_end": days_ist[-1].isoformat(),
        "venues_checked": [v.name for v in ordered_venues],
        "free_windows": free_windows[:20],
        "scheduled_bookings_count": len(booking_rows),
        "active_blocks_count": len(block_rows),
        "booking": booking_fact,
        "user_track_record": user_track_record,
    }

    deterministic_md = _build_deterministic_staff_ask_markdown(
        query=safe_query, verified_facts=verified_facts
    )

    ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
    monthly_budget_paise = int(
        await settings_service.get_setting_value(db, redis, "ai.monthly_budget_paise")
    )

    system_prompt = (
        "You are the SJB Institute of Technology (SJBIT) Principal & Staff Decision-Support Assistant. "
        "Answer clearly in crisp Markdown using ONLY the verified PostgreSQL facts in `verified_facts`. "
        "Use clear headings ('### Summary', '### Booking & Verification Checks' or '### Requester Track Record' or '### Available Free Windows', and '### Next Steps'). "
        "NEVER invent booking references, free slots, user counts, spend amounts, or check results."
    )
    history_ctx = (
        f"Conversation history:\n{json.dumps(payload.history[-6:], default=str)}\n\n"
        if payload.history
        else ""
    )
    user_prompt = (
        f"Staff question: {safe_query}\n\n"
        f"{history_ctx}"
        f"verified_facts:\n{json.dumps(verified_facts, default=str)}"
    )

    formatted_answer, source = await _call_staff_llm_with_fallback(
        adapter=adapters.llm,
        redis=redis,
        ai_enabled=ai_enabled,
        monthly_budget_paise=monthly_budget_paise,
        system_prompt=system_prompt,
        user_prompt=user_prompt,
        deterministic_fallback=deterministic_md,
        verified_refs=verified_refs,
    )

    extra_blocks = _build_staff_ask_extra_blocks(
        verified_facts=verified_facts, actions=actions
    )
    blocks = structure_markdown_to_blocks(formatted_answer, extra_blocks=extra_blocks)

    return StaffAiAskResponse(
        query=payload.query,
        formatted_answer=formatted_answer,
        source=source,
        blocks=blocks,
        actions=actions,
        verified_facts=verified_facts,
    )


async def summarize_staff_calendar(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    staff: StaffContext,
    payload: StaffAiSummarizeRequest,
) -> StaffAiSummarizeResponse:
    """Summarize real IST day or month bookings, blocks, attendees, and open availability."""
    effective_ids, venues = await _resolve_effective_venues(
        db, staff=staff, venue_id=payload.venue_id
    )
    now_ist = to_ist(utc_now())

    if payload.scope == "day":
        target_date = payload.date or now_ist.date()
        start_ist = datetime(
            target_date.year, target_date.month, target_date.day, 0, 0, 0, tzinfo=IST
        )
        end_ist = start_ist + timedelta(days=1)
        days_ist = [target_date]
        period_label = target_date.isoformat()
    else:
        if payload.month:
            yr, mo = map(int, payload.month.split("-"))
        elif payload.date:
            yr, mo = payload.date.year, payload.date.month
        else:
            yr, mo = now_ist.year, now_ist.month
        n_days = calendar.monthrange(yr, mo)[1]
        first_day = date_type(yr, mo, 1)
        start_ist = datetime(yr, mo, 1, 0, 0, 0, tzinfo=IST)
        end_ist = start_ist + timedelta(days=n_days)
        days_ist = [first_day + timedelta(days=i) for i in range(n_days)]
        period_label = f"{yr:04d}-{mo:02d}"

    from_utc = ensure_utc(start_ist)
    to_utc = ensure_utc(end_ist)

    blocking_rows = await avail_repo.list_calendar_bookings(
        db, venue_ids=effective_ids, from_at=from_utc, to_at=to_utc
    )
    completed_stmt = (
        select(Booking, Venue.name, User.name)
        .join(Venue, Venue.id == Booking.venue_id)
        .join(User, User.id == Booking.user_id)
        .where(
            Booking.status == BookingStatus.COMPLETED.value,
            and_(Booking.starts_at < to_utc, Booking.ends_at > from_utc),
        )
        .order_by(Booking.starts_at.asc())
    )
    if effective_ids is not None:
        completed_stmt = completed_stmt.where(Booking.venue_id.in_(effective_ids))
    completed_rows = [
        (r[0], str(r[1]), str(r[2])) for r in (await db.execute(completed_stmt)).all()
    ]

    seen_ids: set[uuid.UUID] = set()
    all_booking_rows: list[tuple[Booking, str, str]] = []
    for row in [*blocking_rows, *completed_rows]:
        if row[0].id not in seen_ids:
            seen_ids.add(row[0].id)
            all_booking_rows.append(row)

    block_rows = await avail_repo.list_calendar_blocks(
        db, venue_ids=effective_ids, from_at=from_utc, to_at=to_utc
    )
    default_hours_raw = await settings_service.get_setting_value(
        db, redis, "booking.operating_hours_default"
    )
    default_hours = default_hours_raw if isinstance(default_hours_raw, dict) else {}

    free_windows = _compute_free_windows_for_days(
        venues=venues,
        days_ist=days_ist,
        booking_rows=blocking_rows,
        block_rows=block_rows,
        default_hours=default_hours,
    )

    confirmed_count = sum(
        1
        for b, _, _ in all_booking_rows
        if b.status in {BookingStatus.CONFIRMED.value, BookingStatus.COMPLETED.value}
    )
    pending_count = sum(
        1 for b, _, _ in all_booking_rows if b.status in _PENDING_BOOKING_STATUSES
    )
    internal_count = sum(1 for b, _, _ in all_booking_rows if b.is_internal)
    total_attendees = sum(int(b.attendees) for b, _, _ in all_booking_rows)

    if payload.scope == "day":
        free_venue_names = list(dict.fromkeys(w["venue_name"] for w in free_windows))
        free_venues_or_days = len(free_venue_names)
    else:
        free_days_list = list(dict.fromkeys(w["date"] for w in free_windows))
        free_venues_or_days = len(free_days_list)

    events_summary = [
        {
            "booking_id": str(b.id),
            "reference": b.reference,
            "title": str((b.event_details or {}).get("title") or b.reference),
            "venue_name": v_name,
            "renter_name": r_name,
            "status": b.status,
            "is_internal": bool(b.is_internal),
            "attendees": int(b.attendees),
            "starts_at_ist": format_ist_display(b.starts_at),
            "ends_at_ist": format_ist_display(b.ends_at),
        }
        for b, v_name, r_name in all_booking_rows[:25]
    ]
    blocks_summary = [
        {
            "block_id": str(blk.id),
            "venue_name": v_name,
            "reason": blk.reason,
            "title": blk.title or blk.reason.replace("_", " ").title(),
            "starts_at_ist": format_ist_display(blk.range.lower) if blk.range.lower else None,
            "ends_at_ist": format_ist_display(blk.range.upper) if blk.range.upper else None,
        }
        for blk, v_name in block_rows[:20]
    ]

    day_highlights: dict[str, Any] = {
        "scope": payload.scope,
        "period_label": period_label,
        "total_events": len(all_booking_rows),
        "confirmed": confirmed_count,
        "pending": pending_count,
        "internal": internal_count,
        "blocks": len(block_rows),
        "free_venues_or_days": free_venues_or_days,
        "total_attendees": total_attendees,
        "events": events_summary,
        "block_items": blocks_summary,
        "free_windows_sample": free_windows[:15],
    }

    lines: list[str] = [
        "### Summary",
        (
            f"For **{period_label}** ({payload.scope} summary), there are **{len(all_booking_rows)}** event(s) "
            f"(**{confirmed_count}** confirmed/completed, **{pending_count}** pending, **{internal_count}** internal), "
            f"**{len(block_rows)}** active block(s), **{total_attendees:,}** total attendees, and "
            f"**{free_venues_or_days}** {'venue(s) with open slots' if payload.scope == 'day' else 'day(s) with open availability'}."
        ),
    ]
    if events_summary:
        lines.append("")
        lines.append("### Scheduled Events")
        for ev in events_summary[:10]:
            tag = "Internal" if ev["is_internal"] else str(ev["status"]).replace("_", " ").title()
            lines.append(
                f"- **{ev['title']}** ({ev['reference']} · {ev['venue_name']}) — "
                f"{ev['starts_at_ist']} · {ev['attendees']:,} attendees [{tag}]"
            )
    if blocks_summary:
        lines.append("")
        lines.append("### Campus Blocks")
        for blk in blocks_summary[:6]:
            lines.append(
                f"- **{blk['venue_name']}:** {blk['title']} ({blk['starts_at_ist']} – {blk['ends_at_ist']})"
            )

    deterministic_md = "\n".join(lines)
    ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
    monthly_budget_paise = int(
        await settings_service.get_setting_value(db, redis, "ai.monthly_budget_paise")
    )
    verified_refs = {str(ev["reference"]).upper() for ev in events_summary if ev.get("reference")}

    system_prompt = (
        "You are the SJB Institute of Technology (SJBIT) Principal & Staff Calendar Summarizer. "
        "Summarize the verified day or month schedule cleanly in Markdown ('### Summary', '### Scheduled Events', '### Availability & Next Steps') "
        "using ONLY the provided `day_highlights` JSON. NEVER invent bookings, attendees, or slots."
    )
    user_prompt = f"day_highlights:\n{json.dumps(day_highlights, default=str)}"

    formatted_answer, source = await _call_staff_llm_with_fallback(
        adapter=adapters.llm,
        redis=redis,
        ai_enabled=ai_enabled,
        monthly_budget_paise=monthly_budget_paise,
        system_prompt=system_prompt,
        user_prompt=user_prompt,
        deterministic_fallback=deterministic_md,
        verified_refs=verified_refs,
        max_tokens=550,
    )

    actions: list[dict[str, str]] = [
        {
            "label": f"Open {payload.scope} calendar",
            "route": (
                f"/calendar?date={period_label}"
                if payload.scope == "day"
                else f"/calendar?month={period_label}"
            ),
        }
    ]
    if pending_count > 0:
        actions.append({"label": f"Review {pending_count} pending request(s)", "route": "/requests"})

    extra_blocks: list[AiFormattedBlock] = [
        AiFormattedBlock(
            kind="metrics",
            title=f"{period_label} Operational Snapshot",
            items=[
                {"label": "Total Events", "value": str(len(all_booking_rows)), "tone": "navy"},
                {"label": "Confirmed", "value": str(confirmed_count), "tone": "green"},
                {"label": "Pending", "value": str(pending_count), "tone": "amber" if pending_count > 0 else "green"},
                {"label": "Internal", "value": str(internal_count), "tone": "navy"},
                {"label": "Blocks", "value": str(len(block_rows)), "tone": "amber" if block_rows else "navy"},
                {
                    "label": "Free Venues" if payload.scope == "day" else "Open Days",
                    "value": str(free_venues_or_days),
                    "tone": "green" if free_venues_or_days > 0 else "red",
                },
                {"label": "Attendees", "value": f"{total_attendees:,}", "tone": "navy"},
            ],
        )
    ]
    if free_windows:
        extra_blocks.append(
            AiFormattedBlock(
                kind="slot_list",
                title="Open Availability Highlights (IST)",
                items=[
                    {
                        "label": w["venue_name"],
                        "venue": w["venue_name"],
                        "window": w["window"],
                        "value": w["window"],
                        "detail": f"{w['date']} · {w['hours']}h open",
                        "badge": "Free",
                        "tone": "green",
                    }
                    for w in free_windows[:10]
                ],
            )
        )
    extra_blocks.append(
        AiFormattedBlock(
            kind="actions",
            title="Actions",
            items=[{**a, "tone": "navy"} for a in actions],
        )
    )

    blocks = structure_markdown_to_blocks(formatted_answer, extra_blocks=extra_blocks)
    return StaffAiSummarizeResponse(
        scope=payload.scope,
        period_label=period_label,
        formatted_answer=formatted_answer,
        source=source,
        blocks=blocks,
        day_highlights=day_highlights,
        actions=actions,
    )
