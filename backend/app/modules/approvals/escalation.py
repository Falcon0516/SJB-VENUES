"""Pure deterministic escalation rules engine and plain-language explanation builder."""

import contextlib
import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from app.core.enums import (
    EscalationField,
    EscalationMatchMode,
    EscalationOperator,
    RenterType,
)
from app.core.money import format_inr
from app.core.time import to_ist, utc_now


@dataclass(frozen=True, slots=True)
class EscalationContext:
    venue_id: str | None = None
    venue_name: str | None = None
    venue_tags: tuple[str, ...] = ()
    renter_type: str = RenterType.EXTERNAL_INDIVIDUAL.value
    attendees: int = 0
    duration_hours: float = 0.0
    duration_days: float = 0.0
    total_paise: int = 0
    addons_total_paise: int = 0
    days_ahead: float = 0.0
    is_weekend: bool = False
    event_type: str | None = None


@dataclass(frozen=True, slots=True)
class EscalationRuleSpec:
    id: str
    name: str
    match: str
    conditions: tuple[dict[str, Any], ...]
    effect: dict[str, Any]
    priority: int = 100
    is_active: bool = True


@dataclass(frozen=True, slots=True)
class EscalationMatch:
    rule_id: str
    rule_name: str
    priority: int
    effect: dict[str, Any]
    explanation: str


@dataclass(frozen=True, slots=True)
class EscalationEvaluation:
    needs_principal: bool
    block_admin_only: bool
    forced_policy_id: uuid.UUID | None
    matches: tuple[EscalationMatch, ...]
    reasons: tuple[str, ...]
    plain_language_outcome: str


def build_escalation_context(
    *,
    venue_id: uuid.UUID | str | None = None,
    venue_name: str | None = None,
    venue_tags: list[str] | tuple[str, ...] = (),
    renter_type: str = RenterType.EXTERNAL_INDIVIDUAL.value,
    attendees: int = 0,
    starts_at: datetime | None = None,
    ends_at: datetime | None = None,
    duration_hours: float | None = None,
    duration_days: float | None = None,
    total_paise: int = 0,
    addons_total_paise: int = 0,
    days_ahead: float | None = None,
    is_weekend: bool | None = None,
    event_type: str | None = None,
    now: datetime | None = None,
) -> EscalationContext:
    ref_now = now or utc_now()
    computed_hours = duration_hours if duration_hours is not None else 0.0
    computed_days = duration_days if duration_days is not None else 0.0
    computed_ahead = days_ahead if days_ahead is not None else 0.0
    computed_weekend = is_weekend if is_weekend is not None else False

    if starts_at is not None and ends_at is not None:
        delta_sec = max(0.0, (ends_at - starts_at).total_seconds())
        if duration_hours is None:
            computed_hours = round(delta_sec / 3600.0, 4)
        if duration_days is None:
            computed_days = round(delta_sec / 86400.0, 4)
        if days_ahead is None:
            computed_ahead = round((starts_at - ref_now).total_seconds() / 86400.0, 4)
        if is_weekend is None:
            start_ist = to_ist(starts_at).date()
            end_ist_dt = to_ist(ends_at)
            end_ist = end_ist_dt.date()
            if end_ist_dt.hour == 0 and end_ist_dt.minute == 0 and end_ist > start_ist:
                from datetime import timedelta

                end_ist = end_ist - timedelta(days=1)
            from datetime import timedelta

            cur = start_ist
            while cur <= end_ist:
                if cur.weekday() in (5, 6):
                    computed_weekend = True
                    break
                cur += timedelta(days=1)

    return EscalationContext(
        venue_id=str(venue_id) if venue_id is not None else None,
        venue_name=venue_name,
        venue_tags=tuple(str(t) for t in venue_tags),
        renter_type=renter_type,
        attendees=attendees,
        duration_hours=computed_hours,
        duration_days=computed_days,
        total_paise=total_paise,
        addons_total_paise=addons_total_paise,
        days_ahead=computed_ahead,
        is_weekend=computed_weekend,
        event_type=event_type,
    )


def _extract_field_value(field_name: str, ctx: EscalationContext) -> Any:
    mapping: dict[str, Any] = {
        EscalationField.VENUE_ID.value: ctx.venue_id,
        EscalationField.VENUE_TAG.value: list(ctx.venue_tags),
        EscalationField.RENTER_TYPE.value: ctx.renter_type,
        EscalationField.ATTENDEES.value: ctx.attendees,
        EscalationField.DURATION_HOURS.value: ctx.duration_hours,
        EscalationField.DURATION_DAYS.value: ctx.duration_days,
        EscalationField.TOTAL_PAISE.value: ctx.total_paise,
        EscalationField.ADDONS_TOTAL_PAISE.value: ctx.addons_total_paise,
        EscalationField.DAYS_AHEAD.value: ctx.days_ahead,
        EscalationField.IS_WEEKEND.value: ctx.is_weekend,
        EscalationField.EVENT_TYPE.value: ctx.event_type,
    }
    return mapping.get(field_name)


def _normalize_scalar(val: Any) -> Any:
    if isinstance(val, uuid.UUID):
        return str(val)
    if isinstance(val, str):
        return val.strip().lower()
    return val


def _format_value_human(field_name: str, val: Any) -> str:
    if field_name in {
        EscalationField.TOTAL_PAISE.value,
        EscalationField.ADDONS_TOTAL_PAISE.value,
    } and isinstance(val, (int, float)):
        return format_inr(int(val))
    if isinstance(val, list):
        return ", ".join(str(x) for x in val)
    return str(val)


def _describe_condition(field_name: str, op: str, expected: Any, ctx: EscalationContext | None = None) -> str:
    field_labels = {
        EscalationField.VENUE_ID.value: "Venue",
        EscalationField.VENUE_TAG.value: "Venue tag",
        EscalationField.RENTER_TYPE.value: "Renter type",
        EscalationField.ATTENDEES.value: "Attendance",
        EscalationField.DURATION_HOURS.value: "Duration (hours)",
        EscalationField.DURATION_DAYS.value: "Duration (days)",
        EscalationField.TOTAL_PAISE.value: "Booking total",
        EscalationField.ADDONS_TOTAL_PAISE.value: "Add-ons total",
        EscalationField.DAYS_AHEAD.value: "Lead notice (days)",
        EscalationField.IS_WEEKEND.value: "Weekend event",
        EscalationField.EVENT_TYPE.value: "Event type",
    }
    label = field_labels.get(field_name, field_name)
    if field_name == EscalationField.VENUE_ID.value and ctx and ctx.venue_name and op in {"eq", "in"}:
        return f"Venue is {ctx.venue_name}"
    if field_name == EscalationField.VENUE_TAG.value and ctx and ctx.venue_name and op == "in":
        return f"Venue is {ctx.venue_name}"

    op_phrases = {
        EscalationOperator.EQ.value: "is",
        EscalationOperator.NEQ.value: "is not",
        EscalationOperator.IN.value: "is in",
        EscalationOperator.NOT_IN.value: "is not in",
        EscalationOperator.GT.value: "above",
        EscalationOperator.GTE.value: "at least",
        EscalationOperator.LT.value: "below",
        EscalationOperator.LTE.value: "at most",
    }
    if op == EscalationOperator.BETWEEN.value and isinstance(expected, list) and len(expected) == 2:
        return (
            f"{label} between {_format_value_human(field_name, expected[0])} "
            f"and {_format_value_human(field_name, expected[1])}"
        )
    phrase = op_phrases.get(op, op)
    return f"{label} {phrase} {_format_value_human(field_name, expected)}"


def evaluate_condition(cond: dict[str, Any], ctx: EscalationContext) -> tuple[bool, str]:
    field_name = str(cond.get("field", ""))
    op = str(cond.get("op", ""))
    expected = cond.get("value")
    actual = _extract_field_value(field_name, ctx)
    desc = _describe_condition(field_name, op, expected, ctx)

    if field_name == EscalationField.VENUE_TAG.value:
        actual_tags = {_normalize_scalar(t) for t in (actual or [])}
        if op == EscalationOperator.EQ.value:
            return _normalize_scalar(expected) in actual_tags, desc
        if op == EscalationOperator.NEQ.value:
            return _normalize_scalar(expected) not in actual_tags, desc
        if op == EscalationOperator.IN.value and isinstance(expected, list):
            expected_set = {_normalize_scalar(x) for x in expected}
            return bool(actual_tags & expected_set), desc
        if op == EscalationOperator.NOT_IN.value and isinstance(expected, list):
            expected_set = {_normalize_scalar(x) for x in expected}
            return not bool(actual_tags & expected_set), desc
        return False, desc

    if op == EscalationOperator.EQ.value:
        if actual is None:
            return False, desc
        if isinstance(actual, bool) or isinstance(expected, bool):
            return bool(actual) is bool(expected), desc
        if isinstance(actual, (int, float)) and isinstance(expected, (int, float)):
            return float(actual) == float(expected), desc
        return _normalize_scalar(actual) == _normalize_scalar(expected), desc

    if op == EscalationOperator.NEQ.value:
        if actual is None:
            return expected is not None, desc
        if isinstance(actual, bool) or isinstance(expected, bool):
            return bool(actual) is not bool(expected), desc
        if isinstance(actual, (int, float)) and isinstance(expected, (int, float)):
            return float(actual) != float(expected), desc
        return _normalize_scalar(actual) != _normalize_scalar(expected), desc

    if op == EscalationOperator.IN.value:
        if not isinstance(expected, list) or actual is None:
            return False, desc
        norm_actual = _normalize_scalar(actual)
        return any(_normalize_scalar(item) == norm_actual for item in expected), desc

    if op == EscalationOperator.NOT_IN.value:
        if not isinstance(expected, list):
            return False, desc
        if actual is None:
            return True, desc
        norm_actual = _normalize_scalar(actual)
        return all(_normalize_scalar(item) != norm_actual for item in expected), desc

    if actual is None or expected is None or isinstance(actual, bool):
        return False, desc

    try:
        num_actual = float(actual)
        if op == EscalationOperator.BETWEEN.value:
            if not isinstance(expected, list) or len(expected) != 2:
                return False, desc
            low = float(expected[0])
            high = float(expected[1])
            return low <= num_actual <= high, desc
        num_expected = float(expected)
    except (TypeError, ValueError):
        return False, desc

    if op == EscalationOperator.GT.value:
        return num_actual > num_expected, desc
    if op == EscalationOperator.GTE.value:
        return num_actual >= num_expected, desc
    if op == EscalationOperator.LT.value:
        return num_actual < num_expected, desc
    if op == EscalationOperator.LTE.value:
        return num_actual <= num_expected, desc
    return False, desc


def summarize_rule(
    *,
    name: str,
    match: str,
    conditions: list[dict[str, Any]] | tuple[dict[str, Any], ...],
    effect: dict[str, Any],
) -> str:
    """Produce a plain-English summary of an escalation rule for the Admin UI."""
    if not conditions:
        return f"{name}: no conditions configured."
    clauses = [
        _describe_condition(str(c.get("field", "")), str(c.get("op", "")), c.get("value"))
        for c in conditions
    ]
    joiner = " AND " if match == EscalationMatchMode.ALL.value else " OR "
    req_role = str(effect.get("requires_role", "principal")).replace("_", " ").title()
    parts = [f"Requires {req_role}"]
    if effect.get("block_admin_only", True):
        parts.append("blocks Administration-only approval")
    if effect.get("force_policy_id"):
        parts.append(f"forces policy {effect['force_policy_id']}")
    return f"When {joiner.join(clauses)}: {', '.join(parts)}."


def evaluate_escalation_rules(
    rules: list[EscalationRuleSpec],
    ctx: EscalationContext,
    *,
    base_policy_name: str | None = None,
    policy_names_by_id: dict[uuid.UUID, str] | None = None,
) -> EscalationEvaluation:
    """Deterministically evaluate active escalation rules ordered by priority ascending."""
    ordered = sorted(
        (r for r in rules if r.is_active),
        key=lambda r: (r.priority, r.id),
    )

    matches: list[EscalationMatch] = []
    reasons: list[str] = []
    needs_principal = False
    block_admin_only = False
    forced_policy_id: uuid.UUID | None = None

    for rule in ordered:
        if not rule.conditions:
            continue
        results = [evaluate_condition(cond, ctx) for cond in rule.conditions]
        is_match = (
            all(ok for ok, _ in results)
            if rule.match == EscalationMatchMode.ALL.value
            else any(ok for ok, _ in results)
        )
        if not is_match:
            continue

        matched_clauses = [desc for ok, desc in results if ok]
        explanation = "; ".join(matched_clauses) if matched_clauses else rule.name
        matches.append(
            EscalationMatch(
                rule_id=rule.id,
                rule_name=rule.name,
                priority=rule.priority,
                effect=dict(rule.effect),
                explanation=explanation,
            )
        )
        reasons.append(explanation)

        req_role = str(rule.effect.get("requires_role", "principal"))
        if req_role == "principal" or bool(rule.effect.get("block_admin_only")):
            needs_principal = True
        if bool(rule.effect.get("block_admin_only", False)):
            block_admin_only = True
        raw_force_id = rule.effect.get("force_policy_id")
        if raw_force_id and forced_policy_id is None:
            with contextlib.suppress(ValueError):
                forced_policy_id = uuid.UUID(str(raw_force_id))

    if matches:
        reason_text = "; ".join(reasons)
        forced_note = ""
        if forced_policy_id and policy_names_by_id and forced_policy_id in policy_names_by_id:
            forced_note = f" (approval flow switched to '{policy_names_by_id[forced_policy_id]}')"
        outcome = (
            f"This request would need the Principal because: {reason_text}{forced_note}."
            if needs_principal
            else f"Escalation rule(s) matched: {reason_text}{forced_note}."
        )
    else:
        flow_label = base_policy_name or "the venue's default approval flow"
        outcome = f"No escalation rules matched; {flow_label} applies."

    return EscalationEvaluation(
        needs_principal=needs_principal,
        block_admin_only=block_admin_only,
        forced_policy_id=forced_policy_id,
        matches=tuple(matches),
        reasons=tuple(reasons),
        plain_language_outcome=outcome,
    )
