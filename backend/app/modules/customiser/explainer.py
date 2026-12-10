"""Fact-bound recommendation explainer with anti-hallucination validator and template fallback."""

import asyncio
import json
import re
from typing import Any

from redis.asyncio import Redis

from app.adapters.llm import LLMAdapter, NoneLLMAdapter
from app.core.logging import get_logger
from app.modules.customiser.llm_parser import (
    check_and_reserve_budget,
    estimate_llm_cost_paise,
    record_llm_usage,
)
from app.modules.customiser.schemas import VenueRecommendation

logger = get_logger("app.modules.customiser.explainer")

_FACILITY_READABLE: dict[str, str] = {
    "microphone": "microphones",
    "speakers": "sound system",
    "lighting": "stage lighting",
    "projector": "projector",
    "live_streaming": "live streaming",
    "wifi": "Wi-Fi",
    "power_backup": "power backup",
    "green_room": "green room",
    "parking": "parking",
    "stage": "a stage",
    "ac": "air conditioning",
    "accessibility": "wheelchair access",
}

_NUMBER_RE = re.compile(r"\b\d[\d,]*(?:\.\d+)?\b")


def build_deterministic_reasons(facts: dict[str, Any]) -> list[str]:
    """Generate 2-3 clear plain-language sentences strictly from verified reasons_facts."""
    sentences: list[str] = []

    cap = int(facts.get("venue_capacity") or 0)
    attendees = int(facts.get("attendees") or 0)
    is_tight = bool(facts.get("is_tight"))
    if attendees > 0:
        if is_tight:
            sentences.append(
                f"Seats {cap:,}, a tight fit for your {attendees:,} guests."
            )
        elif cap >= int(attendees * 1.1):
            sentences.append(
                f"Seats {cap:,}, comfortably above your {attendees:,} guests."
            )
        else:
            sentences.append(
                f"Seats {cap:,}, matching your {attendees:,} guests."
            )
    else:
        sentences.append(f"Seats up to {cap:,} guests in a {facts.get('suggested_layout', 'theatre')} setup.")

    matched = [
        _FACILITY_READABLE.get(str(slug), str(slug).replace("_", " "))
        for slug in (facts.get("matched_facilities") or [])
    ]
    if facts.get("has_stage") and "a stage" not in matched:
        matched.insert(0, "a stage")
    if matched:
        if len(matched) == 1:
            fac_text = matched[0]
        else:
            fac_text = f"{', '.join(matched[:-1])} and {matched[-1]}"
        sentences.append(f"Has {fac_text}.")

    cost_inr = str(facts.get("estimated_cost_inr") or "₹0")
    if facts.get("is_over_budget") and facts.get("budget_inr"):
        sentences.append(
            f"Estimated cost is {cost_inr}, slightly above your {facts['budget_inr']} budget."
        )
    elif facts.get("budget_inr"):
        sentences.append(
            f"Estimated cost is {cost_inr}, within your {facts['budget_inr']} budget."
        )
    else:
        sentences.append(f"Estimated cost is {cost_inr}.")

    if facts.get("is_alternative_slot") and facts.get("alternative_window_label"):
        sentences.append(
            f"Available at the nearest open slot: {facts['alternative_window_label']}."
        )

    return sentences[:3]


def _allowed_numeric_tokens(facts: dict[str, Any]) -> set[str]:
    """Collect every legitimate number string derivable from the supplied facts."""
    allowed: set[str] = set()

    def _collect(val: Any) -> None:
        if isinstance(val, bool):
            return
        if isinstance(val, int):
            allowed.add(str(val))
            allowed.add(f"{val:,}")
            if val >= 100 and val % 100 == 0:
                rupees = val // 100
                allowed.add(str(rupees))
                allowed.add(f"{rupees:,}")
        elif isinstance(val, str):
            for m in _NUMBER_RE.findall(val):
                allowed.add(m)
                allowed.add(m.replace(",", ""))
        elif isinstance(val, list):
            for item in val:
                _collect(item)
        elif isinstance(val, dict):
            for item in val.values():
                _collect(item)

    _collect(facts)
    return allowed


def validate_llm_reasons(
    sentences: list[str],
    *,
    facts: dict[str, Any],
    all_venue_names: list[str],
) -> bool:
    """Reject hallucinated venue names, invented prices/numbers, or malformed responses."""
    if not isinstance(sentences, list) or not (1 <= len(sentences) <= 4):
        return False
    combined = " ".join(s.strip() for s in sentences if isinstance(s, str)).strip()
    if not combined or len(combined) > 500:
        return False

    own_name = str(facts.get("venue_name") or "").strip().lower()
    lowered = combined.lower()
    for other_name in all_venue_names:
        candidate = other_name.strip().lower()
        if not candidate or candidate == own_name:
            continue
        # Reject if any other catalog venue is mentioned (and not just substring of own_name)
        if candidate in lowered and candidate not in own_name:
            return False

    allowed_nums = _allowed_numeric_tokens(facts)
    for num_tok in _NUMBER_RE.findall(combined):
        stripped = num_tok.replace(",", "")
        if num_tok not in allowed_nums and stripped not in allowed_nums:
            return False

    return True


async def populate_recommendation_reasons(
    recommendations: list[VenueRecommendation],
    *,
    all_venue_names: list[str],
    adapter: LLMAdapter,
    redis: Redis,
    ai_enabled: bool,
    monthly_budget_paise: int,
) -> tuple[int, int]:
    """Attach deterministic facts-only reasons to all results, optionally phrased by LLM for top 3."""
    if not recommendations:
        return 0, 0

    for rec in recommendations:
        rec.reasons = build_deterministic_reasons(rec.reasons_facts)

    if not ai_enabled or isinstance(adapter, NoneLLMAdapter):
        return 0, 0

    if not await check_and_reserve_budget(redis, monthly_budget_paise=monthly_budget_paise):
        return 0, 0

    top_three = recommendations[:3]
    facts_payload = [
        {"index": idx, "facts": rec.reasons_facts}
        for idx, rec in enumerate(top_three)
    ]

    system_prompt = (
        "You write 2 to 3 short, calm, plain sentences explaining each venue match using ONLY the provided JSON facts. "
        "NEVER mention any venue, price, capacity, or number not explicitly present in that item's facts. "
        'Return ONLY JSON matching {"items": [{"index": 0, "reasons": ["...", "..."]}]}.'
    )
    user_prompt = f"Facts for top {len(top_three)} venues:\n{json.dumps(facts_payload, default=str)}"

    try:
        resp = await asyncio.wait_for(
            adapter.complete(
                system_prompt=system_prompt,
                user_prompt=user_prompt,
                max_tokens=280,
            ),
            timeout=2.2,
        )
    except Exception as exc:
        logger.warning("llm_explainer_failed", error=str(exc))
        return 0, 0

    if resp is None:
        return 0, 0

    tokens_used = resp.input_tokens + resp.output_tokens
    cost_paise = estimate_llm_cost_paise(resp)
    if cost_paise > 0:
        await record_llm_usage(
            redis,
            cost_paise=cost_paise,
            monthly_budget_paise=monthly_budget_paise,
        )

    try:
        text = resp.text.strip()
        fence_m = re.search(r"```(?:json)?\s*([\s\S]*?)```", text, re.I)
        if fence_m:
            text = fence_m.group(1).strip()
        parsed = json.loads(text)
        items = parsed.get("items") if isinstance(parsed, dict) else None
        if not isinstance(items, list):
            return tokens_used, cost_paise
        for item in items:
            if not isinstance(item, dict):
                continue
            idx = item.get("index")
            reasons = item.get("reasons")
            if (
                isinstance(idx, int)
                and 0 <= idx < len(top_three)
                and isinstance(reasons, list)
                and validate_llm_reasons(
                    reasons,
                    facts=top_three[idx].reasons_facts,
                    all_venue_names=all_venue_names,
                )
            ):
                top_three[idx].reasons = [str(r).strip() for r in reasons]
    except Exception as exc:
        logger.info("llm_explainer_validation_fallback", reason=str(exc))

    return tokens_used, cost_paise
