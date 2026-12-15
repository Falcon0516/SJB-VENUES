"""Grok/LLM + deterministic Python <=160-char GSM-7 safe SMS formatting engine."""

import asyncio
import json
import re
from dataclasses import dataclass
from typing import Any, Literal

from app.adapters.llm import NoneLLMAdapter
from app.adapters.registry import AdapterRegistry
from app.core.config import Settings
from app.core.logging import get_logger

logger = get_logger("app.modules.notifications.sms_formatter")

SMSRole = Literal["hod", "renter", "staff", "principal", "management", "broadcast"]
ALLOWED_SMS_ROLES: frozenset[str] = frozenset(
    {"hod", "renter", "staff", "principal", "management", "broadcast"}
)

_MD_LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)]+)\)")
_MD_HEADING_RE = re.compile(r"(^|\s)#{1,6}\s+")
_MD_SYNTAX_RE = re.compile(r"(\*\*|__|~~|`|[*_])")
_WHITESPACE_RE = re.compile(r"\s+")

_CHAR_REPLACEMENTS: dict[str, str] = {
    "₹": "Rs.",
    "–": "-",
    "—": "-",
    "−": "-",
    "‘": "'",
    "’": "'",
    "‚": ",",
    "“": '"',
    "”": '"',
    "„": '"',
    "…": "...",
    "\u00a0": " ",
    "•": "-",
    "·": "-",
}

_VENUE_ABBREV: tuple[tuple[str, str], ...] = (
    ("Auditorium", "Aud"),
    ("Seminar Hall", "Sem Hall"),
    ("Conference Room", "Conf Rm"),
    ("Department", "Dept"),
    ("Indoor Stadium", "Stadium"),
    ("SJBIT ", ""),
)


@dataclass(frozen=True, slots=True)
class FormattedSMSResult:
    """Result of SMS message formatting and <=160-char enforcement."""

    text: str
    used_llm: bool
    char_count: int


def _sanitize_gsm7_plain(raw: str) -> str:
    """Strip markdown, emojis, newlines, and non-GSM-7 symbols; convert ₹ -> Rs."""
    text = str(raw or "")
    for src, dst in _CHAR_REPLACEMENTS.items():
        text = text.replace(src, dst)

    text = _MD_LINK_RE.sub(lambda m: f"{m.group(1)} {m.group(2)}", text)
    text = _MD_HEADING_RE.sub(" ", text)
    text = _MD_SYNTAX_RE.sub("", text)
    text = text.replace("\r", " ").replace("\n", " ").replace("\t", " ")

    # Keep printable ASCII (0x20..0x7E) so every SMS gateway sends a single GSM-7 segment.
    ascii_chars = [ch for ch in text if 32 <= ord(ch) <= 126]
    cleaned = _WHITESPACE_RE.sub(" ", "".join(ascii_chars)).strip()
    return cleaned


def _shorten_venue(name: str) -> str:
    short = _sanitize_gsm7_plain(name)
    for src, dst in _VENUE_ABBREV:
        short = re.sub(re.escape(src), dst, short, flags=re.IGNORECASE)
    return _WHITESPACE_RE.sub(" ", short).strip(" ,-")


def _truncate_word_safe(text: str, max_len: int) -> str:
    cleaned = _sanitize_gsm7_plain(text)
    if max_len <= 0:
        return ""
    if len(cleaned) <= max_len:
        return cleaned
    if max_len <= 3:
        return cleaned[:max_len]
    cutoff = max_len - 3
    head = cleaned[:cutoff].rstrip(" ,;:-")
    if " " in head:
        word_head = head.rsplit(" ", 1)[0].rstrip(" ,;:-")
        if len(word_head) >= max(4, cutoff // 2):
            head = word_head
    return f"{head}..."


def _fact_str(facts: dict[str, Any] | None, *keys: str) -> str:
    if not facts:
        return ""
    for key in keys:
        val = facts.get(key)
        if val is not None:
            cleaned = _sanitize_gsm7_plain(str(val))
            if cleaned:
                return cleaned
    return ""


def _is_factually_grounded(cleaned: str, facts: dict[str, Any] | None) -> bool:
    if not cleaned:
        return False
    if not facts:
        return True

    venue_short = _fact_str(facts, "venue_short", "venue")
    booking_ref = _fact_str(facts, "booking_ref")

    expected_tokens: list[str] = []
    if booking_ref:
        expected_tokens.append(booking_ref)
    if venue_short:
        expected_tokens.append(venue_short)
        shortened = _shorten_venue(venue_short)
        if shortened and shortened.lower() != venue_short.lower():
            expected_tokens.append(shortened)

    if not expected_tokens:
        return True

    lowered = cleaned.lower()
    return any(tok.lower() in lowered for tok in expected_tokens)


def _compose_hod_or_staff(
    prefix: str,
    *,
    venue: str,
    status_label: str,
    event_title: str,
    renter_or_org: str,
    date_ist: str,
    booking_ref: str,
    amount: str,
    max_chars: int,
) -> str:
    def _assemble(v: str, st: str, ev: str, r: str, dt: str, ref: str, amt: str) -> str:
        head = f"{prefix} {v}: {st}".strip() if v else f"{prefix} {st}".strip()
        if not v and not st:
            head = prefix
        detail_parts: list[str] = []
        if ev and r:
            detail_parts.append(f"{ev} ({r})")
        elif ev:
            detail_parts.append(ev)
        elif r:
            detail_parts.append(r)
        if dt:
            detail_parts.append(dt)
        if amt:
            detail_parts.append(amt)

        body = head
        if detail_parts:
            body = f"{head} - {', '.join(detail_parts)}"
        if ref:
            body = f"{body} [{ref}]"
        return f"{body}." if not body.endswith(".") else body

    v_short = _shorten_venue(venue) if venue else ""
    if amount:
        attempts = [
            (venue, status_label, event_title, renter_or_org, date_ist, booking_ref, amount),
            (v_short or venue, status_label, event_title, renter_or_org, date_ist, booking_ref, amount),
            (
                v_short or venue,
                status_label,
                _truncate_word_safe(event_title, 26),
                _truncate_word_safe(renter_or_org, 22),
                date_ist,
                booking_ref,
                amount,
            ),
            (
                v_short or venue,
                status_label,
                _truncate_word_safe(event_title, 22),
                _truncate_word_safe(renter_or_org, 18),
                "",
                booking_ref,
                amount,
            ),
            (v_short or venue, status_label, _truncate_word_safe(event_title, 20), "", "", booking_ref, amount),
            (v_short or venue, status_label, "", "", "", booking_ref, amount),
        ]
    else:
        attempts = [
            (venue, status_label, event_title, renter_or_org, date_ist, booking_ref, ""),
            (
                v_short or venue,
                status_label,
                event_title,
                renter_or_org,
                date_ist,
                booking_ref,
                "",
            ),
            (
                v_short or venue,
                status_label,
                _truncate_word_safe(event_title, 26),
                _truncate_word_safe(renter_or_org, 18),
                date_ist,
                booking_ref,
                "",
            ),
            (v_short or venue, status_label, _truncate_word_safe(event_title, 22), "", date_ist, booking_ref, ""),
            (v_short or venue, status_label, "", "", date_ist, booking_ref, ""),
            (v_short or venue, status_label, "", "", "", booking_ref, ""),
        ]
    for args in attempts:
        candidate = _assemble(*args)
        if len(candidate) <= max_chars:
            return candidate

    ref_suffix = f" [{booking_ref}]." if booking_ref else "."
    if len(ref_suffix) >= max_chars:
        return (booking_ref or prefix)[:max_chars]
    head_budget = max_chars - len(ref_suffix)
    core = _assemble(v_short or venue, status_label, "", "", "", "", amount).rstrip(".")
    return f"{_truncate_word_safe(core, head_budget)}{ref_suffix}"


def _format_deterministic_sms(
    *,
    facts: dict[str, Any] | None,
    event: str = "",
    role: str = "renter",
    max_chars: int = 160,
) -> str:
    """Deterministic Python role-aware formatter guaranteed <= max_chars."""
    norm_role = role if role in ALLOWED_SMS_ROLES else "renter"
    venue = _fact_str(facts, "venue_short", "venue")
    v_short = _shorten_venue(venue) if venue else ""
    booking_ref = _fact_str(facts, "booking_ref")
    status_label = _fact_str(facts, "status_label") or (
        event.replace("_", " ").title() if event else "Update"
    )
    event_title = _fact_str(facts, "event_title", "title")
    renter_or_org = _fact_str(facts, "renter_or_org", "renter_name", "organisation")
    date_ist = _fact_str(facts, "date_ist", "date")
    amount = _fact_str(facts, "amount", "refund_amount")
    deadline = _fact_str(facts, "deadline")
    pay_link = _fact_str(facts, "pay_link", "action_url")
    reason = _fact_str(facts, "reason")
    message = _fact_str(facts, "message", "body")
    title = _fact_str(facts, "title", "subject")

    if norm_role == "broadcast":
        if title and message:
            full = f"[SJB] {title}: {message}"
            if len(full) <= max_chars:
                return full
            short_title = _truncate_word_safe(title, 32)
            prefix = f"[SJB] {short_title}: "
            if len(prefix) < max_chars - 10:
                return f"{prefix}{_truncate_word_safe(message, max_chars - len(prefix))}"
            return _truncate_word_safe(full, max_chars)
        raw_bc = f"[SJB] {message or title or 'Campus venue update.'}"
        return _truncate_word_safe(raw_bc, max_chars)

    if norm_role == "hod":
        return _compose_hod_or_staff(
            "[SJB]",
            venue=venue,
            status_label=status_label,
            event_title=event_title,
            renter_or_org=renter_or_org,
            date_ist=date_ist,
            booking_ref=booking_ref,
            amount="",
            max_chars=max_chars,
        )

    if norm_role in {"principal", "management", "staff"}:
        prefix = {
            "principal": "[SJB Principal]",
            "management": "[SJB Mgmt]",
            "staff": "[SJB Staff]",
        }[norm_role]
        return _compose_hod_or_staff(
            prefix,
            venue=venue,
            status_label=status_label,
            event_title=event_title,
            renter_or_org=renter_or_org,
            date_ist=date_ist,
            booking_ref=booking_ref,
            amount=amount,
            max_chars=max_chars,
        )

    # Renter role
    ev_lower = event.lower()
    candidates: list[str] = []
    if message and not venue and not booking_ref:
        candidates.append(f"[SJB] {message}")

    if "approved" in ev_lower or "pay" in ev_lower and "received" not in ev_lower:
        for v_opt in (venue, v_short):
            if not v_opt and not booking_ref:
                continue
            ref_lbl = f"{booking_ref} ({v_opt})" if booking_ref and v_opt else (booking_ref or v_opt)
            pay_part = f"Pay {amount}" if amount else "Complete payment"
            dl_part = f" by {deadline}" if deadline else ""
            if pay_link:
                candidates.append(f"[SJB] {ref_lbl} approved. {pay_part}{dl_part}: {pay_link}")
            candidates.append(f"[SJB] {ref_lbl} approved. {pay_part}{dl_part}.")
    elif "payment_received" in ev_lower or "confirmed" in ev_lower:
        for v_opt in (venue, v_short):
            amt_part = f" Paid {amount}." if amount else ""
            dt_part = f", {date_ist}" if date_ist else ""
            ref_part = f" [{booking_ref}]" if booking_ref else ""
            candidates.append(f"[SJB] Confirmed: {v_opt}{dt_part}.{amt_part}{ref_part}".strip())
    elif "reject" in ev_lower or "cancel" in ev_lower:
        for v_opt in (venue, v_short):
            ref_lbl = f"{v_opt} ({booking_ref})" if v_opt and booking_ref else (booking_ref or v_opt)
            rsn_part = f" Reason: {reason}" if reason else ""
            candidates.append(f"[SJB] {ref_lbl} {status_label}.{rsn_part}".strip())
    else:
        for v_opt in (venue, v_short):
            dt_part = f", {date_ist}" if date_ist else ""
            ref_part = f" [{booking_ref}]" if booking_ref else ""
            msg_part = f" {message}" if message and not dt_part else ""
            candidates.append(f"[SJB] {status_label}: {v_opt}{dt_part}{ref_part}.{msg_part}".strip())

    for cand in candidates:
        cleaned = _sanitize_gsm7_plain(cand)
        if cleaned and len(cleaned) <= max_chars:
            return cleaned

    if message:
        msg_cand = _sanitize_gsm7_plain(
            f"[SJB] {message} [{booking_ref}]" if booking_ref and booking_ref not in message else f"[SJB] {message}"
        )
        if len(msg_cand) <= max_chars:
            return msg_cand

    fallback_core = candidates[-1] if candidates else f"[SJB] {status_label} {booking_ref}".strip()
    if booking_ref and booking_ref not in fallback_core[: max_chars - 3]:
        suffix = f" [{booking_ref}]"
        if len(suffix) < max_chars:
            return f"{_truncate_word_safe(fallback_core, max_chars - len(suffix))}{suffix}"
    return _truncate_word_safe(fallback_core, max_chars)


def _enforce_with_fallback_flag(
    text: str,
    *,
    facts: dict[str, Any] | None = None,
    role: str = "renter",
    event: str = "",
    max_chars: int = 160,
) -> tuple[str, bool]:
    """Return (safe_sms_text, fell_back_to_deterministic)."""
    limit = max(20, int(max_chars))
    cleaned = _sanitize_gsm7_plain(text)
    if not cleaned or not _is_factually_grounded(cleaned, facts):
        return _format_deterministic_sms(facts=facts, event=event, role=role, max_chars=limit), True

    if len(cleaned) <= limit:
        return cleaned, False

    if facts:
        det = _format_deterministic_sms(facts=facts, event=event, role=role, max_chars=limit)
        booking_ref = _fact_str(facts, "booking_ref")
        truncated = _truncate_word_safe(cleaned, limit)
        if booking_ref and booking_ref.lower() not in truncated.lower():
            return det, True
        return truncated, False

    return _truncate_word_safe(cleaned, limit), False


def enforce_sms_160_limit(
    text: str,
    *,
    facts: dict[str, Any] | None = None,
    role: str = "renter",
    max_chars: int = 160,
) -> str:
    """Normalize any SMS candidate to single-line GSM-7 plain text <= max_chars."""
    final_text, _ = _enforce_with_fallback_flag(
        text,
        facts=facts,
        role=role,
        max_chars=max_chars,
    )
    return final_text


async def format_sms_message(
    adapters: AdapterRegistry | None,
    settings: Settings,
    *,
    recipient_role: str,
    event: str,
    facts: dict[str, Any],
) -> FormattedSMSResult:
    """Format an SMS via Grok/LLM (3s timeout) when configured, always enforced <=160 chars."""
    role = recipient_role if recipient_role in ALLOWED_SMS_ROLES else "renter"
    max_chars = max(40, int(getattr(settings, "sms_max_chars", 160) or 160))

    llm_adapter = getattr(adapters, "llm", None) if adapters is not None else None
    if llm_adapter is not None and not isinstance(llm_adapter, NoneLLMAdapter):
        sanitized_facts = {
            str(k): _sanitize_gsm7_plain(str(v))
            for k, v in facts.items()
            if v is not None and str(v).strip()
        }
        system_prompt = (
            f"You write ONE single-line plain-text SMS strictly under {max_chars} characters "
            "for SJB Institute of Technology Venue Hub. "
            "Use ONLY the exact facts provided in the JSON. "
            "Never invent dates, amounts, phone numbers, or links. "
            "No markdown, no emojis, no bullet points, no newlines. "
            "Always use 'Rs.' instead of the rupee symbol. "
            "Keep booking_ref and venue name intact."
        )
        user_prompt = json.dumps(
            {
                "recipient_role": role,
                "event": event,
                "max_chars": max_chars,
                "facts": sanitized_facts,
            },
            ensure_ascii=True,
        )
        try:
            resp = await asyncio.wait_for(
                llm_adapter.complete(
                    system_prompt=system_prompt,
                    user_prompt=user_prompt,
                    max_tokens=90,
                ),
                timeout=3.0,
            )
            if resp is not None and resp.text and resp.text.strip():
                final_text, fell_back = _enforce_with_fallback_flag(
                    resp.text,
                    facts=facts,
                    role=role,
                    event=event,
                    max_chars=max_chars,
                )
                return FormattedSMSResult(
                    text=final_text,
                    used_llm=not fell_back,
                    char_count=len(final_text),
                )
        except Exception as exc:
            logger.warning(
                "sms_llm_format_fallback",
                notif_event=event,
                recipient_role=role,
                error=str(exc)[:200],
            )

    det_text = _format_deterministic_sms(
        facts=facts,
        event=event,
        role=role,
        max_chars=max_chars,
    )
    return FormattedSMSResult(
        text=det_text,
        used_llm=False,
        char_count=len(det_text),
    )
