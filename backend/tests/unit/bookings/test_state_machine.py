"""Pure unit tests for the booking lifecycle state machine (no database required)."""

import pytest

from app.core.enums import TERMINAL_BOOKING_STATUSES, BookingMode, BookingStatus, ErrorCode
from app.core.errors import AppError
from app.modules.bookings.state_machine import (
    NON_TERMINAL_BOOKING_STATUSES,
    TRANSITION_MATRIX,
    ActorKind,
    BookingTrigger,
    TransitionContext,
    allowed_next_statuses,
    assert_transition,
    can_transition,
)


def _valid_ctx(
    from_status: BookingStatus,
    to_status: BookingStatus,
    actor: ActorKind,
) -> TransitionContext:
    booking_mode = (
        BookingMode.INSTANT
        if (from_status == BookingStatus.DRAFT and to_status == BookingStatus.PAYMENT_PENDING)
        else BookingMode.REQUEST
    )
    return TransitionContext(
        from_status=from_status,
        to_status=to_status,
        actor=actor,
        booking_mode=booking_mode,
        policy_satisfied=True,
        reason="Valid justification provided for transition.",
        conditions=["No external sound equipment after 8 PM"],
    )


def test_full_transition_matrix_legal_and_illegal_moves() -> None:
    """Exhaustively test every (from, to, actor) triple against TRANSITION_MATRIX."""
    actors: tuple[ActorKind, ...] = ("renter", "staff", "system")

    for src in BookingStatus:
        for dst in BookingStatus:
            for actor in actors:
                rule = TRANSITION_MATRIX.get((src, dst))
                ctx = _valid_ctx(src, dst, actor)
                if rule is not None and actor in rule.allowed_actors:
                    assert assert_transition(ctx) == dst
                    assert can_transition(ctx) is True
                else:
                    with pytest.raises(AppError) as exc:
                        assert_transition(ctx)
                    assert exc.value.code == ErrorCode.INVALID_TRANSITION
                    assert exc.value.status_code == 409
                    assert can_transition(ctx) is False


def test_terminal_states_have_no_normal_outbound_transitions() -> None:
    actors: tuple[ActorKind, ...] = ("renter", "staff", "system")
    for terminal in TERMINAL_BOOKING_STATUSES:
        for actor in actors:
            assert allowed_next_statuses(terminal, actor) == set()
            for dst in BookingStatus:
                with pytest.raises(AppError) as exc:
                    assert_transition(_valid_ctx(terminal, dst, actor))
                assert exc.value.code == ErrorCode.INVALID_TRANSITION


def test_all_non_terminal_statuses_allow_renter_and_staff_cancel() -> None:
    for status_val in NON_TERMINAL_BOOKING_STATUSES:
        for actor in ("renter", "staff"):
            assert (
                assert_transition(
                    TransitionContext(
                        from_status=status_val,
                        to_status=BookingStatus.CANCELLED,
                        actor=actor,  # type: ignore[arg-type]
                    )
                )
                == BookingStatus.CANCELLED
            )
        with pytest.raises(AppError) as exc:
            assert_transition(
                TransitionContext(
                    from_status=status_val,
                    to_status=BookingStatus.CANCELLED,
                    actor="system",
                )
            )
        assert exc.value.code == ErrorCode.INVALID_TRANSITION


def test_guard_functions_enforce_mode_policy_reason_and_conditions() -> None:
    # Instant venue cannot submit to requested; request venue cannot submit to payment_pending
    with pytest.raises(AppError) as exc1:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.DRAFT,
                to_status=BookingStatus.REQUESTED,
                actor="renter",
                booking_mode=BookingMode.INSTANT,
            )
        )
    assert exc1.value.code == ErrorCode.INVALID_TRANSITION

    with pytest.raises(AppError) as exc2:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.DRAFT,
                to_status=BookingStatus.PAYMENT_PENDING,
                actor="renter",
                booking_mode=BookingMode.REQUEST,
            )
        )
    assert exc2.value.code == ErrorCode.INVALID_TRANSITION

    # Approval requires satisfied policy
    with pytest.raises(AppError) as exc3:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.UNDER_REVIEW,
                to_status=BookingStatus.APPROVED,
                actor="staff",
                policy_satisfied=False,
            )
        )
    assert exc3.value.code == ErrorCode.INVALID_TRANSITION

    # Approve with conditions requires at least one condition
    with pytest.raises(AppError) as exc4:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.UNDER_REVIEW,
                to_status=BookingStatus.APPROVED,
                actor="staff",
                trigger=BookingTrigger.APPROVE_WITH_CONDITIONS,
                policy_satisfied=True,
                conditions=[],
            )
        )
    assert exc4.value.code == ErrorCode.INVALID_TRANSITION

    # Reject requires reason >= 10 characters
    with pytest.raises(AppError) as exc5:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.REQUESTED,
                to_status=BookingStatus.REJECTED,
                actor="staff",
                reason="Too short",
            )
        )
    assert exc5.value.code == ErrorCode.INVALID_TRANSITION

    # Request changes requires non-empty reason
    with pytest.raises(AppError) as exc6:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.REQUESTED,
                to_status=BookingStatus.NEEDS_CHANGES,
                actor="staff",
                reason="   ",
            )
        )
    assert exc6.value.code == ErrorCode.INVALID_TRANSITION


def test_undo_and_override_require_explicit_authorization_guards() -> None:
    # Undo succeeds only when undo_valid=True and actor=staff
    assert (
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.APPROVED,
                to_status=BookingStatus.UNDER_REVIEW,
                actor="staff",
                trigger=BookingTrigger.UNDO,
                undo_valid=True,
            )
        )
        == BookingStatus.UNDER_REVIEW
    )
    assert (
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.REJECTED,
                to_status=BookingStatus.REQUESTED,
                actor="staff",
                trigger=BookingTrigger.UNDO,
                undo_valid=True,
            )
        )
        == BookingStatus.REQUESTED
    )

    with pytest.raises(AppError) as exc_undo:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.APPROVED,
                to_status=BookingStatus.UNDER_REVIEW,
                actor="staff",
                trigger=BookingTrigger.UNDO,
                undo_valid=False,
            )
        )
    assert exc_undo.value.code == ErrorCode.INVALID_TRANSITION

    # Override succeeds from rejected -> approved when override_authorized=True + reason >= 10 chars
    assert (
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.REJECTED,
                to_status=BookingStatus.APPROVED,
                actor="staff",
                trigger=BookingTrigger.OVERRIDE,
                override_authorized=True,
                reason="Principal override for university symposium.",
            )
        )
        == BookingStatus.APPROVED
    )

    with pytest.raises(AppError) as exc_override:
        assert_transition(
            TransitionContext(
                from_status=BookingStatus.REJECTED,
                to_status=BookingStatus.APPROVED,
                actor="staff",
                trigger=BookingTrigger.OVERRIDE,
                override_authorized=False,
                reason="Principal override for university symposium.",
            )
        )
    assert exc_override.value.code == ErrorCode.INVALID_TRANSITION
