"""Customiser business service: parse, cache, rate-limit, score, explain, and persist."""

import hashlib
import json
import re
import uuid
from typing import Any

from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.config import Settings, get_settings
from app.core.models.auth import User
from app.modules.customiser import repository
from app.modules.customiser.explainer import (
    DEFAULT_EXAMPLE_PROMPTS,
    build_deterministic_reasons,
    generate_concierge_answer,
    populate_recommendation_reasons,
)
from app.modules.customiser.llm_parser import parse_with_llm_or_rules
from app.modules.customiser.redaction import (
    neutralize_prompt_injection,
    normalize_for_cache,
    redact_pii,
)
from app.modules.customiser.rules_parser import (
    extract_venue_name_mentions,
    parse_with_rules,
)
from app.modules.customiser.schemas import (
    CustomiserAskMatch,
    CustomiserAskResponse,
    CustomiserHistoryDeleteResponse,
    CustomiserParseRequest,
    CustomiserParseResponse,
    CustomiserRecommendRequest,
    CustomiserRecommendResponse,
    VenueRedirectTarget,
)
from app.modules.customiser.scorer import (
    DEFAULT_WEIGHTS,
    VenueCandidateData,
    normalize_weights,
    parse_recommend_inputs,
    score_candidates,
)
from app.modules.settings import service as settings_service
from app.modules.staff_ai.formatter import AiFormattedBlock, structure_markdown_to_blocks

PARSE_CACHE_TTL_SECONDS = 3600


def _parse_cache_key(normalized_text: str, form_schema_hash: str) -> str:
    digest = hashlib.sha256(f"{form_schema_hash}:{normalized_text}".encode()).hexdigest()
    return f"customiser:parse:v1:{digest}"


def _has_complete_high_confidence(parse_resp: CustomiserParseResponse) -> bool:
    required = {"occupancy", "date_window", "duration_hours", "budget_paise"}
    if not required.issubset(set(parse_resp.fields.keys())):
        return False
    chip_conf = {c.key: c.confidence for c in parse_resp.chips}
    return all(chip_conf.get(k, 0.0) >= 0.85 for k in required)


async def parse_requirements(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    payload: CustomiserParseRequest,
) -> CustomiserParseResponse:
    """Parse free text into structured chips, using cache, rules, and optional LLM."""
    form_schema = await repository.get_published_customiser_form_schema(db)
    schema_hash = hashlib.sha256(
        json.dumps(form_schema or {}, sort_keys=True, default=str).encode("utf-8")
    ).hexdigest()[:12]

    normalized = normalize_for_cache(payload.text)
    cache_key = _parse_cache_key(normalized, schema_hash)
    cached = await redis.get(cache_key)
    if cached is not None:
        return CustomiserParseResponse.model_validate_json(cached)

    advance_days = int(
        await settings_service.get_setting_value(db, redis, "booking.advance_window_days")
    )
    min_lead_hours = int(
        await settings_service.get_setting_value(db, redis, "booking.min_lead_hours")
    )
    ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
    flag_enabled = bool(
        await settings_service.get_setting_value(db, redis, "flags.ai_customiser_enabled")
    )
    monthly_budget_paise = int(
        await settings_service.get_setting_value(db, redis, "ai.monthly_budget_paise")
    )

    rules_preview = parse_with_rules(
        payload.text,
        form_schema=form_schema,
        advance_window_days=advance_days,
        min_lead_hours=min_lead_hours,
    )
    # Rule §10: do not call LLM when rules already yielded every required field with high confidence in guided mode
    if payload.mode == "guided" and _has_complete_high_confidence(rules_preview):
        result = rules_preview
    else:
        result, _tokens, _cost = await parse_with_llm_or_rules(
            payload.text,
            adapter=adapters.llm,
            redis=redis,
            ai_enabled=(ai_enabled and flag_enabled),
            monthly_budget_paise=monthly_budget_paise,
            form_schema=form_schema,
            advance_window_days=advance_days,
            min_lead_hours=min_lead_hours,
        )

    await redis.set(cache_key, result.model_dump_json(), ex=PARSE_CACHE_TTL_SECONDS)
    return result


async def recommend_venues(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    *,
    payload: CustomiserRecommendRequest,
    user: User | None = None,
) -> CustomiserRecommendResponse:
    """Apply SQL hard filters, deterministic scoring, optional LLM explanations, and persist redacted history."""
    answers = dict(payload.answers)
    parsed_inputs = parse_recommend_inputs(answers)

    raw_weights = await settings_service.get_setting_value(db, redis, "ai.weights")
    applied_weights = normalize_weights(raw_weights if isinstance(raw_weights, dict) else DEFAULT_WEIGHTS)
    tax_config = await settings_service.get_setting_value(db, redis, "tax.config")
    deposit_policy = await settings_service.get_setting_value(db, redis, "deposit.policy")
    default_hours = await settings_service.get_setting_value(
        db, redis, "booking.operating_hours_default"
    )
    advance_days = int(
        await settings_service.get_setting_value(db, redis, "booking.advance_window_days")
    )
    min_lead_hours = int(
        await settings_service.get_setting_value(db, redis, "booking.min_lead_hours")
    )
    max_duration_hours = int(
        await settings_service.get_setting_value(db, redis, "booking.max_duration_hours")
    )
    ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
    flag_enabled = bool(
        await settings_service.get_setting_value(db, redis, "flags.ai_customiser_enabled")
    )
    monthly_budget_paise = int(
        await settings_service.get_setting_value(db, redis, "ai.monthly_budget_paise")
    )

    candidates = await repository.load_candidate_venues(
        db,
        attendees=parsed_inputs["attendees"],
        starts_at=parsed_inputs["starts_at"],
        ends_at=parsed_inputs["ends_at"],
        default_hours=default_hours if isinstance(default_hours, dict) else {},
        include_alternatives=payload.include_alternatives,
    )
    pricing_rules = await repository.list_active_pricing_rules(db)
    all_venue_names = await repository.list_all_active_venue_names(db)

    results, alternatives_note = score_candidates(
        candidates,
        answers=answers,
        weights=applied_weights,
        pricing_rules=pricing_rules,
        tax_config=tax_config if isinstance(tax_config, dict) else {},
        deposit_policy=deposit_policy if isinstance(deposit_policy, dict) else {},
        default_hours=default_hours if isinstance(default_hours, dict) else {},
        global_min_lead_hours=min_lead_hours,
        global_advance_days=advance_days,
        global_max_duration_hours=max_duration_hours,
        allow_alternatives=False,
    )

    if not results and payload.include_alternatives and parsed_inputs["starts_at"] is not None:
        results, alternatives_note = score_candidates(
            candidates,
            answers=answers,
            weights=applied_weights,
            pricing_rules=pricing_rules,
            tax_config=tax_config if isinstance(tax_config, dict) else {},
            deposit_policy=deposit_policy if isinstance(deposit_policy, dict) else {},
            default_hours=default_hours if isinstance(default_hours, dict) else {},
            global_min_lead_hours=min_lead_hours,
            global_advance_days=advance_days,
            global_max_duration_hours=max_duration_hours,
            allow_alternatives=True,
        )

    tokens_used, cost_paise = await populate_recommendation_reasons(
        results,
        all_venue_names=all_venue_names,
        adapter=adapters.llm,
        redis=redis,
        ai_enabled=(ai_enabled and flag_enabled),
        monthly_budget_paise=monthly_budget_paise,
    )

    redacted_raw = redact_pii(payload.raw_text) if payload.raw_text else None
    redacted_answers: dict[str, Any] = {
        k: (redact_pii(v) if isinstance(v, str) else v) for k, v in answers.items()
    }
    compact_results = [
        {
            "venue_id": str(r.venue.id),
            "slug": r.venue.slug,
            "match_percent": r.match_percent,
            "estimated_cost_paise": r.estimated_cost_paise,
        }
        for r in results[:10]
    ]
    await repository.insert_customiser_request(
        db,
        user_id=user.id if user else None,
        raw_text=redacted_raw,
        parsed=redacted_answers,
        results=compact_results,
        llm_tokens_used=tokens_used,
        llm_cost_paise=cost_paise,
    )
    await db.commit()

    return CustomiserRecommendResponse(
        results=results,
        alternatives_note=alternatives_note,
        applied_weights=applied_weights,
    )


_CLARIFY_SPORTS_RE = re.compile(
    r"\b(?:indoor\s+stadium|indor\s+stadium|badminton\s+(?:stadium|court)|"
    r"play|playing|sports?|match|matches|game|games|athletics?|"
    r"badminton|table\s+tennis|tt|indoor\s+games?|tournament)\b",
    re.I,
)
_CLARIFY_AUDITORIUM_RE = re.compile(r"\bauditorium\b", re.I)
_SPORTS_KW_SET: frozenset[str] = frozenset(
    {
        "sports",
        "badminton",
        "table_tennis",
        "chess",
        "carrom",
        "basketball",
        "volleyball",
        "indoor_games",
        "tournament",
    }
)


def _merge_multiturn_fields(
    prior_fields: dict[str, Any],
    current_fields: dict[str, Any],
) -> dict[str, Any]:
    merged = dict(prior_fields)
    for key, val in current_fields.items():
        if val is None:
            continue
        if key == "activity_keywords" and isinstance(val, list):
            prior_kws = list(merged.get("activity_keywords") or [])
            combined = list(dict.fromkeys([*prior_kws, *val]))
            merged["activity_keywords"] = combined
        elif key == "facilities" and isinstance(val, list):
            prior_facs = list(merged.get("facilities") or [])
            merged["facilities"] = list(dict.fromkeys([*prior_facs, *val]))
        else:
            merged[key] = val
    return merged


def _apply_confirmed_intent(
    confirmed_intent: str,
    *,
    answers: dict[str, Any],
    candidates: list[VenueCandidateData],
    preferred_venue_names: list[str],
) -> list[str]:
    intent_l = confirmed_intent.strip().lower()
    if not intent_l:
        return preferred_venue_names

    if any(tok in intent_l for tok in ("sports_indoor_stadium", "indoor_stadium", "stadium", "sports")):
        answers["event_type"] = "sports"
        kws = [str(k) for k in (answers.get("activity_keywords") or [])]
        if "indoor_games" not in kws:
            kws.append("indoor_games")
        answers["activity_keywords"] = kws
        stadium_names = [
            c.venue.name
            for c in candidates
            if "stadium" in c.venue.name.lower() or (c.category or "").lower() == "sports"
        ]
        return stadium_names or ["Indoor Stadium"]

    if "seminar" in intent_l:
        answers["event_type"] = "seminar"
        answers["activity_keywords"] = [
            k for k in (answers.get("activity_keywords") or []) if str(k).lower() not in _SPORTS_KW_SET
        ]
        if "ise" in intent_l:
            matched = [
                c.venue.name
                for c in candidates
                if "ise" in c.venue.name.lower() or (c.venue.department_code or "").lower() == "ise"
            ]
            if matched:
                return matched
        if "csc" in intent_l or "cse" in intent_l:
            matched = [
                c.venue.name
                for c in candidates
                if any(t in c.venue.name.lower() for t in ("csc", "cse"))
                or (c.venue.department_code or "").lower() in {"csc", "cse"}
            ]
            if matched:
                return matched
        if "dept" in intent_l:
            matched = [
                c.venue.name
                for c in candidates
                if "department" in c.venue.name.lower() or "dept" in c.venue.slug.lower()
            ]
            if matched:
                return matched
        seminar_names = [
            c.venue.name
            for c in candidates
            if (c.category or "").lower() == "seminar_hall" or "seminar" in c.venue.name.lower()
        ]
        if seminar_names:
            return seminar_names
        return [n for n in preferred_venue_names if "stadium" not in n.lower()]

    if "auditorium" in intent_l:
        if not answers.get("event_type"):
            answers["event_type"] = "conference"
        aud_names = [
            c.venue.name
            for c in candidates
            if (c.category or "").lower() == "auditorium" or "auditorium" in c.venue.name.lower()
        ]
        return aud_names or ["Main Auditorium"]

    if "gallery" in intent_l:
        gal_names = [
            c.venue.name
            for c in candidates
            if (c.category or "").lower() == "gallery" or "gallery" in c.venue.name.lower()
        ]
        return gal_names or preferred_venue_names

    if "board" in intent_l or "meeting" in intent_l:
        answers["event_type"] = "meeting"
        board_names = [
            c.venue.name
            for c in candidates
            if "board" in c.venue.name.lower() or (c.category or "").lower() == "conference"
        ]
        return board_names or preferred_venue_names

    if "schedule_half_day" in intent_l:
        answers.setdefault("duration_hours", 4)
    elif "schedule_full_day" in intent_l:
        answers.setdefault("duration_hours", 8)

    return preferred_venue_names


def _evaluate_clarification_gate(
    *,
    query: str,
    answers: dict[str, Any],
    preferred_venue_names: list[str],
    candidates: list[VenueCandidateData],
    has_prior_user_turn: bool,
    confirmed_intent: str | None,
) -> tuple[bool, list[dict[str, Any]]]:
    if (confirmed_intent or "").strip() or has_prior_user_turn:
        return False, []

    mentions_stadium = any("stadium" in n.lower() for n in preferred_venue_names) or bool(
        re.search(r"\b(?:indoor|indor)\s+stadium\b|\bbadminton\s+(?:stadium|court)\b", query, re.I)
    )
    mentions_sports = (
        answers.get("event_type") == "sports"
        or bool(set(answers.get("activity_keywords") or []) & _SPORTS_KW_SET)
        or bool(_CLARIFY_SPORTS_RE.search(query))
    )
    mentions_auditorium = any("auditorium" in n.lower() for n in preferred_venue_names) or bool(
        _CLARIFY_AUDITORIUM_RE.search(query)
    )

    if not (mentions_stadium or mentions_sports or mentions_auditorium):
        return False, []

    occ_raw = answers.get("occupancy")
    occ = int(occ_raw) if occ_raw is not None else None
    small_headcount_tension = occ is not None and occ <= 120
    missing_core_details = (
        occ is None
        or answers.get("event_type") is None
        or answers.get("date_window") is None
        or answers.get("duration_hours") is None
    )
    if not (small_headcount_tension or missing_core_details):
        return False, []

    stadium_name = next(
        (
            c.venue.name
            for c in candidates
            if "stadium" in c.venue.name.lower() or (c.category or "").lower() == "sports"
        ),
        "Indoor Stadium",
    )
    auditorium_name = next(
        (
            c.venue.name
            for c in candidates
            if "auditorium" in c.venue.name.lower() or (c.category or "").lower() == "auditorium"
        ),
        "Main Auditorium",
    )
    seminar_halls = [
        c.venue.name
        for c in candidates
        if (c.category or "").lower() == "seminar_hall" or "seminar" in c.venue.name.lower()
    ]
    seminar_label = "/".join(seminar_halls[:2]) if seminar_halls else "ISE/CSC Seminar Hall"
    occ_label = occ or (60 if (mentions_stadium or mentions_sports) else 100)

    questions: list[dict[str, Any]] = []
    if mentions_stadium or mentions_sports:
        questions.append(
            {
                "id": "activity_venue_setup",
                "question": "How many participants & what activity setup should I lock in?",
                "options": [
                    {
                        "label": f"~{occ_label} players for Indoor Sports / Badminton -> {stadium_name}",
                        "query_append": f"Indoor sports or badminton at {stadium_name} for {occ_label} players",
                        "intent": "sports_indoor_stadium",
                    },
                    {
                        "label": f"~{occ_label} attendees for a Technical Seminar / Meeting -> {seminar_label}",
                        "query_append": f"Technical seminar or meeting at {seminar_label} for {occ_label} attendees",
                        "intent": "seminar_hall",
                    },
                    {
                        "label": "Keep open & add event date + hours",
                        "query_append": "next Saturday from 9am to 1pm (4 hours)",
                        "intent": "add_details",
                    },
                ],
            }
        )
    else:
        questions.append(
            {
                "id": "activity_venue_setup",
                "question": "How many participants & what activity setup should I lock in?",
                "options": [
                    {
                        "label": f"~{occ_label} guests for Stage / Cultural / Convocation -> {auditorium_name}",
                        "query_append": f"Stage event at {auditorium_name} for {occ_label} guests",
                        "intent": "auditorium",
                    },
                    {
                        "label": f"~{occ_label} attendees for a Technical Seminar / Meeting -> {seminar_label}",
                        "query_append": f"Technical seminar or meeting at {seminar_label} for {occ_label} attendees",
                        "intent": "seminar_hall",
                    },
                    {
                        "label": "Keep open & add event date + hours",
                        "query_append": "next Saturday from 9am to 1pm (4 hours)",
                        "intent": "add_details",
                    },
                ],
            }
        )

    if answers.get("date_window") is None or answers.get("duration_hours") is None:
        questions.append(
            {
                "id": "schedule_details",
                "question": "What date and time window do you need?",
                "options": [
                    {
                        "label": "Half-day morning (9:00 AM – 1:00 PM IST)",
                        "query_append": "next Saturday morning 9am to 1pm (4 hours)",
                        "intent": "schedule_half_day",
                    },
                    {
                        "label": "Full-day (9:00 AM – 5:00 PM IST)",
                        "query_append": "next Saturday full day 9am to 5pm (8 hours)",
                        "intent": "schedule_full_day",
                    },
                ],
            }
        )

    return True, questions


async def ask_concierge(
    db: AsyncSession,
    redis: Redis,
    adapters: AdapterRegistry,
    settings: Settings | None = None,
    *,
    user_id: uuid.UUID | None = None,
    query: str,
    history: list[dict[str, str]] | None = None,
    confirmed_intent: str | None = None,
) -> CustomiserAskResponse:
    """Multi-turn natural-language AI venue concierge with clarification gate, scoring, and structured blocks."""
    _ = settings or get_settings()
    redacted_query = redact_pii(query)
    safe_query = neutralize_prompt_injection(redacted_query)

    sanitized_history: list[dict[str, str]] = []
    prior_user_msgs: list[str] = []
    for msg in history or []:
        role = str(msg.get("role") or "").strip().lower()
        content = str(msg.get("content") or "").strip()
        if not content or role not in {"user", "assistant"}:
            continue
        clean_content = neutralize_prompt_injection(redact_pii(content))
        if not clean_content:
            continue
        sanitized_history.append({"role": role, "content": clean_content})
        if role == "user":
            prior_user_msgs.append(clean_content)

    form_schema = await repository.get_published_customiser_form_schema(db)
    raw_weights = await settings_service.get_setting_value(db, redis, "ai.weights")
    applied_weights = normalize_weights(
        raw_weights if isinstance(raw_weights, dict) else DEFAULT_WEIGHTS
    )
    tax_config = await settings_service.get_setting_value(db, redis, "tax.config")
    deposit_policy = await settings_service.get_setting_value(db, redis, "deposit.policy")
    default_hours = await settings_service.get_setting_value(
        db, redis, "booking.operating_hours_default"
    )
    advance_days = int(
        await settings_service.get_setting_value(db, redis, "booking.advance_window_days")
    )
    min_lead_hours = int(
        await settings_service.get_setting_value(db, redis, "booking.min_lead_hours")
    )
    max_duration_hours = int(
        await settings_service.get_setting_value(db, redis, "booking.max_duration_hours")
    )
    ai_enabled = bool(await settings_service.get_setting_value(db, redis, "ai.enabled"))
    flag_enabled = bool(
        await settings_service.get_setting_value(db, redis, "flags.ai_customiser_enabled")
    )
    monthly_budget_paise = int(
        await settings_service.get_setting_value(db, redis, "ai.monthly_budget_paise")
    )

    current_parsed = parse_with_rules(
        safe_query or redacted_query,
        form_schema=form_schema,
        advance_window_days=advance_days,
        min_lead_hours=min_lead_hours,
    )
    if prior_user_msgs:
        prior_parsed = parse_with_rules(
            " ".join(prior_user_msgs),
            form_schema=form_schema,
            advance_window_days=advance_days,
            min_lead_hours=min_lead_hours,
        )
        answers: dict[str, Any] = _merge_multiturn_fields(
            prior_parsed.fields, current_parsed.fields
        )
    else:
        answers = dict(current_parsed.fields)

    parsed_inputs = parse_recommend_inputs(answers)

    # Always load complete active catalog (attendees=0) so the concierge has full factual context
    candidates = await repository.load_candidate_venues(
        db,
        attendees=0,
        starts_at=parsed_inputs["starts_at"],
        ends_at=parsed_inputs["ends_at"],
        default_hours=default_hours if isinstance(default_hours, dict) else {},
        include_alternatives=True,
    )
    pricing_rules = await repository.list_active_pricing_rules(db)

    venue_catalog_tuples = [
        (c.venue.name, c.venue.slug, c.venue.location_text, c.venue.department_code)
        for c in candidates
    ]
    preferred_venue_names = extract_venue_name_mentions(safe_query, venue_catalog_tuples)
    if not preferred_venue_names and prior_user_msgs:
        # Only inherit prior venue mention when current turn didn't pivot event category
        prior_mentions = extract_venue_name_mentions(
            " ".join(prior_user_msgs), venue_catalog_tuples
        )
        cur_et = current_parsed.fields.get("event_type")
        if cur_et in {"seminar", "workshop", "meeting"}:
            preferred_venue_names = [n for n in prior_mentions if "stadium" not in n.lower()]
        else:
            preferred_venue_names = prior_mentions

    if confirmed_intent and confirmed_intent.strip():
        preferred_venue_names = _apply_confirmed_intent(
            confirmed_intent,
            answers=answers,
            candidates=candidates,
            preferred_venue_names=preferred_venue_names,
        )
        parsed_inputs = parse_recommend_inputs(answers)

    if preferred_venue_names:
        answers["preferred_venue_names"] = preferred_venue_names

    needs_clarification, clarifying_questions = _evaluate_clarification_gate(
        query=safe_query or redacted_query,
        answers=answers,
        preferred_venue_names=preferred_venue_names,
        candidates=candidates,
        has_prior_user_turn=bool(prior_user_msgs),
        confirmed_intent=confirmed_intent,
    )

    tax_cfg = tax_config if isinstance(tax_config, dict) else {}
    dep_cfg = deposit_policy if isinstance(deposit_policy, dict) else {}
    hours_cfg = default_hours if isinstance(default_hours, dict) else {}

    results, _ = score_candidates(
        candidates,
        answers=answers,
        weights=applied_weights,
        pricing_rules=pricing_rules,
        tax_config=tax_cfg,
        deposit_policy=dep_cfg,
        default_hours=hours_cfg,
        global_min_lead_hours=min_lead_hours,
        global_advance_days=advance_days,
        global_max_duration_hours=max_duration_hours,
        allow_alternatives=False,
    )

    if not results and parsed_inputs["starts_at"] is not None:
        results, _ = score_candidates(
            candidates,
            answers=answers,
            weights=applied_weights,
            pricing_rules=pricing_rules,
            tax_config=tax_cfg,
            deposit_policy=dep_cfg,
            default_hours=hours_cfg,
            global_min_lead_hours=min_lead_hours,
            global_advance_days=advance_days,
            global_max_duration_hours=max_duration_hours,
            allow_alternatives=True,
        )

    # Graceful fallback for general Q&A, extreme occupancy, or overly tight filters
    if not results and candidates:
        max_cap = max((c.venue.capacity for c in candidates), default=0)
        occ_val = int(answers.get("occupancy") or 0)
        keep_keys = {
            "event_type",
            "activity_keywords",
            "preferred_venue_names",
            "ac",
            "accessibility",
            "duration_hours",
        }
        if 0 < occ_val <= max_cap:
            keep_keys.add("occupancy")
        relaxed_answers = {k: v for k, v in answers.items() if k in keep_keys}
        results, _ = score_candidates(
            candidates,
            answers=relaxed_answers,
            weights=applied_weights,
            pricing_rules=pricing_rules,
            tax_config=tax_cfg,
            deposit_policy=dep_cfg,
            default_hours=hours_cfg,
            global_min_lead_hours=min_lead_hours,
            global_advance_days=advance_days,
            global_max_duration_hours=max_duration_hours,
            allow_alternatives=True,
        )

    candidates_by_slug = {c.venue.slug: c for c in candidates}
    matches: list[CustomiserAskMatch] = []
    for rec in results[:5]:
        reasons = build_deterministic_reasons(rec.reasons_facts)
        cand = candidates_by_slug.get(rec.venue.slug)
        rules_note = (
            cand.rules_text
            if cand and cand.rules_text
            else (
                str(rec.reasons_facts["rules_note"])
                if rec.reasons_facts.get("rules_note")
                else None
            )
        )
        matches.append(
            CustomiserAskMatch(
                venue=rec.venue,
                match_percent=rec.match_percent,
                label=rec.label,
                reasons=reasons,
                estimated_cost_paise=rec.estimated_cost_paise,
                rules_note=rules_note,
                redirect=VenueRedirectTarget(
                    venue_detail_path=f"/venues/{rec.venue.slug}",
                    venue_detail_label=f"View {rec.venue.name}",
                    book_path=f"/venues/{rec.venue.slug}/book",
                    book_label=f"Book {rec.venue.name}",
                    prefill=rec.prefill,
                ),
            )
        )

    formatted_answer, source, tokens_used, cost_paise = await generate_concierge_answer(
        query=safe_query or redacted_query,
        matches=matches,
        candidates=candidates,
        parsed_fields=answers,
        preferred_venue_names=preferred_venue_names,
        adapter=adapters.llm,
        redis=redis,
        ai_enabled=(ai_enabled and flag_enabled),
        monthly_budget_paise=monthly_budget_paise,
        needs_clarification=needs_clarification,
        clarifying_questions=clarifying_questions,
        history=sanitized_history,
    )

    extra_blocks: list[AiFormattedBlock] = []
    if needs_clarification and clarifying_questions:
        extra_blocks.append(
            AiFormattedBlock(
                kind="clarification",
                title="Confirmation needed",
                body="Confirm your activity setup and timing before locking in a venue:",
                items=[
                    {
                        "label": str(opt.get("label") or ""),
                        "detail": str(q.get("question") or ""),
                        "badge": str(opt.get("intent") or ""),
                        "intent": str(opt.get("intent") or ""),
                        "query_append": str(opt.get("query_append") or ""),
                        "tone": "amber",
                    }
                    for q in clarifying_questions
                    for opt in (q.get("options") or [])
                ],
                badges=["Needs confirmation"],
            )
        )
    if matches:
        top_match = matches[0]
        extra_blocks.append(
            AiFormattedBlock(
                kind="actions",
                title="Recommended Actions",
                items=[
                    {
                        "label": top_match.redirect.venue_detail_label,
                        "route": top_match.redirect.venue_detail_path,
                        "tone": "navy",
                    },
                    {
                        "label": top_match.redirect.book_label,
                        "route": top_match.redirect.book_path,
                        "tone": "green",
                    },
                ],
            )
        )

    formatted_blocks = structure_markdown_to_blocks(
        formatted_answer, extra_blocks=extra_blocks
    )

    compact_results = [
        {
            "venue_id": str(m.venue.id),
            "slug": m.venue.slug,
            "match_percent": m.match_percent,
            "estimated_cost_paise": m.estimated_cost_paise,
        }
        for m in matches
    ]
    await repository.insert_customiser_request(
        db,
        user_id=user_id,
        raw_text=redacted_query,
        parsed={
            k: (redact_pii(v) if isinstance(v, str) else v) for k, v in answers.items()
        },
        results=compact_results,
        llm_tokens_used=tokens_used,
        llm_cost_paise=cost_paise,
    )
    await db.commit()

    return CustomiserAskResponse(
        query=redacted_query,
        formatted_answer=formatted_answer,
        source=source,
        matches=matches,
        example_prompts=list(DEFAULT_EXAMPLE_PROMPTS),
        needs_clarification=needs_clarification,
        clarifying_questions=clarifying_questions,
        blocks=[b.model_dump() for b in formatted_blocks],
    )


async def delete_my_history(db: AsyncSession, *, user: User) -> CustomiserHistoryDeleteResponse:
    deleted_count = await repository.delete_user_customiser_history(db, user.id)
    await db.commit()
    return CustomiserHistoryDeleteResponse(
        deleted_count=deleted_count,
        message=f"Deleted {deleted_count} customiser history record(s).",
    )
