"""Pure data-driven booking lifecycle state machine and guard functions (no database)."""

from collections.abc import Callable
from dataclasses import dataclass
from enum import StrEnum
from typing import Literal

from fastapi import status

from app.core.enums import (
    TERMINAL_BOOKING_STATUSES,
    BookingEventType,
    BookingMode,
    BookingStatus,
    ErrorCode,
)
from app.core.errors import AppError

ActorKind = Literal["renter", "staff", "system"]

NON_TERMINAL_BOOKING_STATUSES: frozenset[BookingStatus] = frozenset(
    s for s in BookingStatus if s not in TERMINAL_BOOKING_STATUSES
)


class BookingTrigger(StrEnum):
    SUBMIT = "submit"
    OPEN_REVIEW = "open_review"
    APPROVE = "approve"
    APPROVE_WITH_CONDITIONS = "approve_with_conditions"
    REQUEST_CHANGES = "request_changes"
    RESUBMIT = "resubmit"
    REJECT = "reject"
    FORWARD = "forward"
    PAYMENT_CAPTURED = "payment_captured"
    EXPIRE_HOLD = "expire_hold"
    EXPIRE_PAYMENT_DEADLINE = "expire_payment_deadline"
    EXPIRE_STALE = "expire_stale"
    COMPLETE = "complete"
    CANCEL = "cancel"
    UNDO = "undo"
    OVERRIDE = "override"


@dataclass(frozen=True, slots=True)
class TransitionContext:
    from_status: BookingStatus
    to_status: BookingStatus
    actor: ActorKind
    trigger: BookingTrigger | None = None
    booking_mode: BookingMode = BookingMode.REQUEST
    policy_satisfied: bool = False
    reason: str | None = None
    conditions: list[str] | None = None
    undo_valid: bool = False
    override_authorized: bool = False


GuardFn = Callable[[TransitionContext], tuple[bool, str | None]]


@dataclass(frozen=True, slots=True)
class TransitionRule:
    allowed_actors: frozenset[ActorKind]
    guard: GuardFn | None = None
    description: str = ""


def _guard_request_mode(ctx: TransitionContext) -> tuple[bool, str | None]:
    if ctx.booking_mode != BookingMode.REQUEST:
        return False, "Request submission requires request booking mode."
    return True, None


def _guard_instant_mode(ctx: TransitionContext) -> tuple[bool, str | None]:
    if ctx.booking_mode != BookingMode.INSTANT:
        return False, "Instant payment-pending submission requires instant booking mode."
    return True, None


def _guard_policy_satisfied(ctx: TransitionContext) -> tuple[bool, str | None]:
    if not ctx.policy_satisfied:
        return False, "Approval policy requirements are not yet satisfied."
    if ctx.trigger == BookingTrigger.APPROVE_WITH_CONDITIONS:
        cleaned = [c.strip() for c in (ctx.conditions or []) if c.strip()]
        if not cleaned:
            return False, "At least one condition is required when approving with conditions."
    return True, None


def _guard_reason_present(ctx: TransitionContext) -> tuple[bool, str | None]:
    if not ctx.reason or not ctx.reason.strip():
        return False, "A reason or list of changes is required."
    return True, None


def _guard_reject_reason(ctx: TransitionContext) -> tuple[bool, str | None]:
    if not ctx.reason or len(ctx.reason.strip()) < 10:
        return False, "Rejection requires a reason of at least 10 characters."
    return True, None


def _guard_under_review_step(ctx: TransitionContext) -> tuple[bool, str | None]:
    if ctx.from_status == BookingStatus.UNDER_REVIEW and ctx.trigger not in {
        BookingTrigger.FORWARD,
        BookingTrigger.APPROVE,
        BookingTrigger.APPROVE_WITH_CONDITIONS,
        BookingTrigger.OPEN_REVIEW,
        None,
    }:
        return False, "Illegal self-transition in under_review."
    return True, None


def _build_transition_matrix() -> dict[tuple[BookingStatus, BookingStatus], TransitionRule]:
    matrix: dict[tuple[BookingStatus, BookingStatus], TransitionRule] = {
        (BookingStatus.DRAFT, BookingStatus.REQUESTED): TransitionRule(
            allowed_actors=frozenset({"renter"}),
            guard=_guard_request_mode,
            description="Renter submits draft booking for review (request mode).",
        ),
        (BookingStatus.DRAFT, BookingStatus.PAYMENT_PENDING): TransitionRule(
            allowed_actors=frozenset({"renter"}),
            guard=_guard_instant_mode,
            description="Renter submits draft booking into checkout hold (instant mode).",
        ),
        (BookingStatus.REQUESTED, BookingStatus.UNDER_REVIEW): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            description="Staff opens request for review, forwards, or records partial step.",
        ),
        (BookingStatus.UNDER_REVIEW, BookingStatus.UNDER_REVIEW): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_under_review_step,
            description="Staff forwards request or completes a partial multi-step approval.",
        ),
        (BookingStatus.REQUESTED, BookingStatus.APPROVED): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_policy_satisfied,
            description="Staff grants final approval satisfying the approval policy.",
        ),
        (BookingStatus.UNDER_REVIEW, BookingStatus.APPROVED): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_policy_satisfied,
            description="Staff grants final approval satisfying the approval policy.",
        ),
        (BookingStatus.REQUESTED, BookingStatus.NEEDS_CHANGES): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_reason_present,
            description="Staff requests changes from the renter.",
        ),
        (BookingStatus.UNDER_REVIEW, BookingStatus.NEEDS_CHANGES): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_reason_present,
            description="Staff requests changes from the renter.",
        ),
        (BookingStatus.NEEDS_CHANGES, BookingStatus.REQUESTED): TransitionRule(
            allowed_actors=frozenset({"renter"}),
            description="Renter edits and resubmits booking request.",
        ),
        (BookingStatus.REQUESTED, BookingStatus.REJECTED): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_reject_reason,
            description="Staff rejects booking request with mandatory reason.",
        ),
        (BookingStatus.UNDER_REVIEW, BookingStatus.REJECTED): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_reject_reason,
            description="Staff rejects booking request with mandatory reason.",
        ),
        (BookingStatus.NEEDS_CHANGES, BookingStatus.REJECTED): TransitionRule(
            allowed_actors=frozenset({"staff"}),
            guard=_guard_reject_reason,
            description="Staff rejects booking request awaiting changes with mandatory reason.",
        ),
        (BookingStatus.REQUESTED, BookingStatus.EXPIRED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System expires stale requested booking past auto_expire_hours.",
        ),
        (BookingStatus.UNDER_REVIEW, BookingStatus.EXPIRED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System expires stale under-review booking past auto_expire_hours.",
        ),
        (BookingStatus.NEEDS_CHANGES, BookingStatus.EXPIRED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System expires stale needs-changes booking past auto_expire_hours.",
        ),
        (BookingStatus.APPROVED, BookingStatus.CONFIRMED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System confirms approved booking on captured payment.",
        ),
        (BookingStatus.APPROVED, BookingStatus.EXPIRED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System expires approved booking past payment deadline.",
        ),
        (BookingStatus.PAYMENT_PENDING, BookingStatus.CONFIRMED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System confirms instant booking on captured payment.",
        ),
        (BookingStatus.PAYMENT_PENDING, BookingStatus.EXPIRED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System expires instant checkout hold past hold_expires_at.",
        ),
        (BookingStatus.CONFIRMED, BookingStatus.COMPLETED): TransitionRule(
            allowed_actors=frozenset({"system"}),
            description="System marks confirmed booking completed after ends_at.",
        ),
    }

    for non_terminal in NON_TERMINAL_BOOKING_STATUSES:
        matrix[(non_terminal, BookingStatus.CANCELLED)] = TransitionRule(
            allowed_actors=frozenset({"renter", "staff"}),
            description=f"Renter or staff cancels {non_terminal.value} booking.",
        )
    return matrix


TRANSITION_MATRIX: dict[tuple[BookingStatus, BookingStatus], TransitionRule] = (
    _build_transition_matrix()
)


_UNDO_ALLOWED_FROM: frozenset[BookingStatus] = frozenset(
    {BookingStatus.APPROVED, BookingStatus.UNDER_REVIEW, BookingStatus.REJECTED}
)
_UNDO_ALLOWED_TO: frozenset[BookingStatus] = frozenset(
    {BookingStatus.REQUESTED, BookingStatus.UNDER_REVIEW, BookingStatus.NEEDS_CHANGES}
)
_OVERRIDE_ALLOWED_TO: frozenset[BookingStatus] = frozenset(
    {
        BookingStatus.APPROVED,
        BookingStatus.CONFIRMED,
        BookingStatus.REJECTED,
        BookingStatus.CANCELLED,
    }
)


def assert_transition(ctx: TransitionContext) -> BookingStatus:
    """Validate a booking status move against the transition matrix and guards."""
    if ctx.trigger == BookingTrigger.UNDO:
        if (
            ctx.actor == "staff"
            and ctx.undo_valid
            and ctx.from_status in _UNDO_ALLOWED_FROM
            and ctx.to_status in _UNDO_ALLOWED_TO
        ):
            return ctx.to_status
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Cannot undo transition from '{ctx.from_status.value}' to '{ctx.to_status.value}'.",
            details={"from": ctx.from_status.value, "to": ctx.to_status.value, "trigger": "undo"},
            status_code=status.HTTP_409_CONFLICT,
        )

    if ctx.trigger == BookingTrigger.OVERRIDE:
        if (
            ctx.actor == "staff"
            and ctx.override_authorized
            and ctx.reason is not None
            and len(ctx.reason.strip()) >= 10
            and ctx.to_status in _OVERRIDE_ALLOWED_TO
            and ctx.from_status != BookingStatus.COMPLETED
        ):
            return ctx.to_status
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Override transition from '{ctx.from_status.value}' to '{ctx.to_status.value}' is not permitted.",
            details={
                "from": ctx.from_status.value,
                "to": ctx.to_status.value,
                "trigger": "override",
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    rule = TRANSITION_MATRIX.get((ctx.from_status, ctx.to_status))
    if rule is None:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Transition from '{ctx.from_status.value}' to '{ctx.to_status.value}' is not allowed.",
            details={
                "from": ctx.from_status.value,
                "to": ctx.to_status.value,
                "actor": ctx.actor,
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    if ctx.actor not in rule.allowed_actors:
        raise AppError(
            ErrorCode.INVALID_TRANSITION,
            f"Actor '{ctx.actor}' cannot transition booking from '{ctx.from_status.value}' to '{ctx.to_status.value}'.",
            details={
                "from": ctx.from_status.value,
                "to": ctx.to_status.value,
                "actor": ctx.actor,
                "allowed_actors": sorted(rule.allowed_actors),
            },
            status_code=status.HTTP_409_CONFLICT,
        )

    if rule.guard is not None:
        ok, err_msg = rule.guard(ctx)
        if not ok:
            raise AppError(
                ErrorCode.INVALID_TRANSITION,
                err_msg or "Booking transition guard failed.",
                details={
                    "from": ctx.from_status.value,
                    "to": ctx.to_status.value,
                    "actor": ctx.actor,
                },
                status_code=status.HTTP_409_CONFLICT,
            )

    return ctx.to_status


def can_transition(ctx: TransitionContext) -> bool:
    """Return True if the transition and guards succeed, False otherwise."""
    try:
        assert_transition(ctx)
    except AppError:
        return False
    return True


def allowed_next_statuses(
    from_status: BookingStatus,
    actor: ActorKind,
) -> set[BookingStatus]:
    """Return all destination statuses reachable from `from_status` by `actor`."""
    return {
        to_st
        for (src, to_st), rule in TRANSITION_MATRIX.items()
        if src == from_status and actor in rule.allowed_actors
    }


def event_type_for_transition(
    from_status: BookingStatus,
    to_status: BookingStatus,
    trigger: BookingTrigger | None = None,
) -> BookingEventType:
    """Map a booking transition to its canonical BookingEventType."""
    if trigger == BookingTrigger.FORWARD:
        return BookingEventType.FORWARDED
    if trigger == BookingTrigger.APPROVE_WITH_CONDITIONS and to_status == BookingStatus.APPROVED:
        return BookingEventType.APPROVED_WITH_CONDITIONS
    if trigger == BookingTrigger.RESUBMIT or (
        from_status == BookingStatus.NEEDS_CHANGES and to_status == BookingStatus.REQUESTED
    ):
        return BookingEventType.RESUBMITTED

    mapping: dict[BookingStatus, BookingEventType] = {
        BookingStatus.REQUESTED: BookingEventType.SUBMITTED,
        BookingStatus.PAYMENT_PENDING: BookingEventType.SUBMITTED,
        BookingStatus.UNDER_REVIEW: BookingEventType.OPENED_FOR_REVIEW,
        BookingStatus.APPROVED: BookingEventType.APPROVED,
        BookingStatus.NEEDS_CHANGES: BookingEventType.CHANGES_REQUESTED,
        BookingStatus.REJECTED: BookingEventType.REJECTED,
        BookingStatus.CONFIRMED: BookingEventType.CONFIRMED,
        BookingStatus.COMPLETED: BookingEventType.COMPLETED,
        BookingStatus.EXPIRED: BookingEventType.EXPIRED,
        BookingStatus.CANCELLED: BookingEventType.CANCELLED,
    }
    return mapping.get(to_status, BookingEventType.NOTE_ADDED)
