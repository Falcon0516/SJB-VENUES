"""Customiser business service: parse, cache, rate-limit, score, explain, and persist."""

import hashlib
import json
from typing import Any

from redis.asyncio import Redis
from sqlalchemy.ext.asyncio import AsyncSession

from app.adapters.registry import AdapterRegistry
from app.core.models.auth import User
from app.modules.customiser import repository
from app.modules.customiser.explainer import populate_recommendation_reasons
from app.modules.customiser.llm_parser import parse_with_llm_or_rules
from app.modules.customiser.redaction import normalize_for_cache, redact_pii
from app.modules.customiser.rules_parser import parse_with_rules
from app.modules.customiser.schemas import (
    CustomiserHistoryDeleteResponse,
    CustomiserParseRequest,
    CustomiserParseResponse,
    CustomiserRecommendRequest,
    CustomiserRecommendResponse,
)
from app.modules.customiser.scorer import (
    DEFAULT_WEIGHTS,
    normalize_weights,
    parse_recommend_inputs,
    score_candidates,
)
from app.modules.settings import service as settings_service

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


async def delete_my_history(db: AsyncSession, *, user: User) -> CustomiserHistoryDeleteResponse:
    deleted_count = await repository.delete_user_customiser_history(db, user.id)
    await db.commit()
    return CustomiserHistoryDeleteResponse(
        deleted_count=deleted_count,
        message=f"Deleted {deleted_count} customiser history record(s).",
    )
