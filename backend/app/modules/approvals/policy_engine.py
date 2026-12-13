"""Pure approval policy progress engine and actor authorization rules."""

import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from fastapi import status

from app.core.enums import ApprovalDecision, ApprovalPolicyMode, ErrorCode, StaffRoleName
from app.core.errors import AppError


@dataclass(frozen=True, slots=True)
class ApprovalStepRecord:
    id: uuid.UUID | None
    step_order: int
    required_role: str
    decided_by: uuid.UUID | None = None
    decided_by_name: str | None = None
    role: str | None = None
    decision: str | None = None
    reason: str | None = None
    conditions: tuple[str, ...] = ()
    decided_at: datetime | None = None


@dataclass(frozen=True, slots=True)
class EvaluatedStep:
    id: uuid.UUID | None
    step_order: int
    required_role: str
    status: str  # "pending" | "approved" | "rejected" | "skipped"
    decided_by: uuid.UUID | None
    decided_by_name: str | None
    role: str | None
    decision: str | None
    reason: str | None
    conditions: tuple[str, ...]
    decided_at: datetime | None


@dataclass(frozen=True, slots=True)
class ApprovalProgress:
    policy_id: uuid.UUID | None
    policy_name: str
    mode: str
    total_steps: int
    completed_steps: int
    steps: tuple[EvaluatedStep, ...]
    allowed_roles_now: tuple[str, ...]
    assigned_to_role: str | None
    block_admin_only: bool
    is_satisfied: bool
    is_rejected: bool
    next_actor: str | None
    summary_text: str


_APPROVAL_DECISIONS = {
    ApprovalDecision.APPROVE.value,
    ApprovalDecision.APPROVE_WITH_CONDITIONS.value,
}


def _role_label(role: str) -> str:
    labels = {
        StaffRoleName.ADMINISTRATION.value: "Administration",
        StaffRoleName.PRINCIPAL.value: "Principal",
        StaffRoleName.SUPER_ADMIN.value: "Super Admin",
    }
    return labels.get(role, role.replace("_", " ").title())


def evaluate_progress(
    policy_snapshot: dict[str, Any] | None,
    records: list[ApprovalStepRecord],
    *,
    assigned_to_role: str | None = None,
) -> ApprovalProgress:
    """Evaluate policy completion status, allowed next roles, and human-readable summary."""
    snap = policy_snapshot or {}
    raw_policy_id = snap.get("policy_id") or snap.get("id")
    policy_id: uuid.UUID | None = None
    if raw_policy_id:
        try:
            policy_id = uuid.UUID(str(raw_policy_id))
        except ValueError:
            policy_id = None

    policy_name = str(snap.get("name", "Standard (either can approve)"))
    mode = str(snap.get("mode", ApprovalPolicyMode.ANY_ONE.value))
    block_admin_only = bool(snap.get("block_admin_only", False))
    effective_assigned = assigned_to_role or snap.get("assigned_to_role")
    next_actor: str | None = None

    ordered_records = sorted(records, key=lambda r: (r.step_order, str(r.id or "")))
    if not ordered_records:
        raw_steps = snap.get("steps") or [{"order": 1, "role": StaffRoleName.PRINCIPAL.value}]
        ordered_records = [
            ApprovalStepRecord(
                id=None,
                step_order=int(s.get("order", 1)),
                required_role=str(s.get("role", StaffRoleName.PRINCIPAL.value)),
            )
            for s in raw_steps
        ]

    rejected_record = next(
        (r for r in ordered_records if r.decision == ApprovalDecision.REJECT.value),
        None,
    )
    if rejected_record is not None:
        evaluated_steps = tuple(
            EvaluatedStep(
                id=r.id,
                step_order=r.step_order,
                required_role=r.required_role,
                status=(
                    "rejected"
                    if r is rejected_record
                    else ("approved" if r.decision in _APPROVAL_DECISIONS else "skipped")
                ),
                decided_by=r.decided_by,
                decided_by_name=r.decided_by_name,
                role=r.role,
                decision=r.decision,
                reason=r.reason,
                conditions=r.conditions,
                decided_at=r.decided_at,
            )
            for r in ordered_records
        )
        return ApprovalProgress(
            policy_id=policy_id,
            policy_name=policy_name,
            mode=mode,
            total_steps=len(evaluated_steps),
            completed_steps=sum(1 for s in evaluated_steps if s.status == "approved"),
            steps=evaluated_steps,
            allowed_roles_now=(),
            assigned_to_role=effective_assigned,
            block_admin_only=block_admin_only,
            is_satisfied=False,
            is_rejected=True,
            next_actor=None,
            summary_text=f"Rejected by {_role_label(rejected_record.role or rejected_record.required_role)}.",
        )

    if mode == ApprovalPolicyMode.ANY_ONE.value:
        approved_rec = next((r for r in ordered_records if r.decision in _APPROVAL_DECISIONS), None)
        if approved_rec is not None:
            evaluated = tuple(
                EvaluatedStep(
                    id=r.id,
                    step_order=r.step_order,
                    required_role=r.required_role,
                    status="approved" if r is approved_rec else "skipped",
                    decided_by=r.decided_by,
                    decided_by_name=r.decided_by_name,
                    role=r.role,
                    decision=r.decision,
                    reason=r.reason,
                    conditions=r.conditions,
                    decided_at=r.decided_at,
                )
                for r in ordered_records
            )
            decider_role = approved_rec.role or approved_rec.required_role
            return ApprovalProgress(
                policy_id=policy_id,
                policy_name=policy_name,
                mode=mode,
                total_steps=1,
                completed_steps=1,
                steps=evaluated,
                allowed_roles_now=(),
                assigned_to_role=effective_assigned,
                block_admin_only=block_admin_only,
                is_satisfied=True,
                is_rejected=False,
                next_actor=None,
                summary_text=f"Approved by {_role_label(decider_role)}.",
            )

        evaluated = tuple(
            EvaluatedStep(
                id=r.id,
                step_order=r.step_order,
                required_role=r.required_role,
                status="skipped"
                if (block_admin_only and r.required_role == StaffRoleName.ADMINISTRATION.value)
                else "pending",
                decided_by=r.decided_by,
                decided_by_name=r.decided_by_name,
                role=r.role,
                decision=r.decision,
                reason=r.reason,
                conditions=r.conditions,
                decided_at=r.decided_at,
            )
            for r in ordered_records
        )
        if block_admin_only:
            allowed_roles: tuple[str, ...] = (StaffRoleName.PRINCIPAL.value,)
            next_actor = StaffRoleName.PRINCIPAL.value
            summary = "Escalated: awaiting Principal approval (Administration-only blocked)."
        else:
            seen_roles: list[str] = []
            for r in ordered_records:
                if r.required_role not in seen_roles:
                    seen_roles.append(r.required_role)
            allowed_roles = tuple(seen_roles)
            next_actor = (
                str(effective_assigned)
                if effective_assigned in allowed_roles
                else (allowed_roles[0] if allowed_roles else None)
            )
            if effective_assigned == StaffRoleName.PRINCIPAL.value:
                summary = "Forwarded to Principal for decision."
            else:
                role_names = " or ".join(_role_label(r) for r in allowed_roles)
                summary = f"Awaiting {role_names}."

        return ApprovalProgress(
            policy_id=policy_id,
            policy_name=policy_name,
            mode=mode,
            total_steps=1,
            completed_steps=0,
            steps=evaluated,
            allowed_roles_now=allowed_roles,
            assigned_to_role=effective_assigned,
            block_admin_only=block_admin_only,
            is_satisfied=False,
            is_rejected=False,
            next_actor=next_actor,
            summary_text=summary,
        )

    if mode == ApprovalPolicyMode.SEQUENTIAL.value:
        distinct_orders = sorted({r.step_order for r in ordered_records})
        completed_orders: set[int] = set()
        current_order: int | None = None
        for order_val in distinct_orders:
            group = [r for r in ordered_records if r.step_order == order_val]
            if all(r.decision in _APPROVAL_DECISIONS for r in group):
                completed_orders.add(order_val)
            elif current_order is None:
                current_order = order_val

        # If forwarded explicitly to Principal while an earlier step was waiting, allow Principal on final Principal step
        forwarded_to_principal = (
            effective_assigned == StaffRoleName.PRINCIPAL.value
            and current_order is not None
            and any(r.required_role == StaffRoleName.PRINCIPAL.value for r in ordered_records)
        )
        if forwarded_to_principal:
            principal_order = next(
                (
                    r.step_order
                    for r in ordered_records
                    if r.required_role == StaffRoleName.PRINCIPAL.value
                    and r.decision not in _APPROVAL_DECISIONS
                ),
                current_order,
            )
            current_order = principal_order

        is_satisfied = len(completed_orders) == len(distinct_orders)
        evaluated = tuple(
            EvaluatedStep(
                id=r.id,
                step_order=r.step_order,
                required_role=r.required_role,
                status=(
                    "approved"
                    if r.decision in _APPROVAL_DECISIONS
                    else (
                        "skipped"
                        if (forwarded_to_principal and current_order is not None and r.step_order < current_order)
                        else "pending"
                    )
                ),
                decided_by=r.decided_by,
                decided_by_name=r.decided_by_name,
                role=r.role,
                decision=r.decision,
                reason=r.reason,
                conditions=r.conditions,
                decided_at=r.decided_at,
            )
            for r in ordered_records
        )

        # If forwarded to principal and principal step itself is approved, satisfied!
        if forwarded_to_principal and current_order is None:
            is_satisfied = True

        if is_satisfied:
            return ApprovalProgress(
                policy_id=policy_id,
                policy_name=policy_name,
                mode=mode,
                total_steps=len(distinct_orders),
                completed_steps=len(distinct_orders),
                steps=evaluated,
                allowed_roles_now=(),
                assigned_to_role=effective_assigned,
                block_admin_only=block_admin_only,
                is_satisfied=True,
                is_rejected=False,
                next_actor=None,
                summary_text=f"All {len(distinct_orders)} sequential step(s) approved.",
            )

        assert current_order is not None
        active_group = [
            r
            for r in ordered_records
            if r.step_order == current_order and r.decision not in _APPROVAL_DECISIONS
        ]
        allowed_list: list[str] = []
        for r in active_group:
            if r.required_role not in allowed_list:
                allowed_list.append(r.required_role)
        if effective_assigned == StaffRoleName.PRINCIPAL.value and StaffRoleName.PRINCIPAL.value not in allowed_list:
            allowed_list.append(StaffRoleName.PRINCIPAL.value)

        step_index = distinct_orders.index(current_order) + 1
        next_actor = allowed_list[0] if allowed_list else None
        summary = (
            f"Step {step_index} of {len(distinct_orders)}: with {_role_label(next_actor)}"
            if next_actor
            else f"Step {step_index} of {len(distinct_orders)}"
        )
        return ApprovalProgress(
            policy_id=policy_id,
            policy_name=policy_name,
            mode=mode,
            total_steps=len(distinct_orders),
            completed_steps=len(completed_orders),
            steps=evaluated,
            allowed_roles_now=tuple(allowed_list),
            assigned_to_role=effective_assigned,
            block_admin_only=block_admin_only,
            is_satisfied=False,
            is_rejected=False,
            next_actor=next_actor,
            summary_text=summary,
        )

    # all_required mode
    evaluated = tuple(
        EvaluatedStep(
            id=r.id,
            step_order=r.step_order,
            required_role=r.required_role,
            status="approved" if r.decision in _APPROVAL_DECISIONS else "pending",
            decided_by=r.decided_by,
            decided_by_name=r.decided_by_name,
            role=r.role,
            decision=r.decision,
            reason=r.reason,
            conditions=r.conditions,
            decided_at=r.decided_at,
        )
        for r in ordered_records
    )
    completed_count = sum(1 for s in evaluated if s.status == "approved")
    pending_roles: list[str] = []
    for s in evaluated:
        if s.status == "pending" and s.required_role not in pending_roles:
            pending_roles.append(s.required_role)

    is_satisfied = len(pending_roles) == 0
    if is_satisfied:
        summary = f"All {len(evaluated)} required approvals completed."
        next_actor = None
    else:
        next_actor = (
            effective_assigned
            if effective_assigned in pending_roles
            else pending_roles[0]
        )
        summary = (
            f"{completed_count} of {len(evaluated)} approvals complete; awaiting "
            + " and ".join(_role_label(r) for r in pending_roles)
            + "."
        )

    return ApprovalProgress(
        policy_id=policy_id,
        policy_name=policy_name,
        mode=mode,
        total_steps=len(evaluated),
        completed_steps=completed_count,
        steps=evaluated,
        allowed_roles_now=tuple(pending_roles),
        assigned_to_role=effective_assigned,
        block_admin_only=block_admin_only,
        is_satisfied=is_satisfied,
        is_rejected=False,
        next_actor=next_actor,
        summary_text=summary,
    )


def assert_actor_can_decide(
    *,
    action: ApprovalDecision,
    staff_roles: list[str],
    progress: ApprovalProgress,
    policy_snapshot: dict[str, Any] | None,
) -> str:
    """Verify actor role is permitted to perform `action` at the current policy stage.

    Returns the effective decision role to record on the Approval row.
    """
    is_super = StaffRoleName.SUPER_ADMIN.value in staff_roles
    is_principal = StaffRoleName.PRINCIPAL.value in staff_roles
    snap = policy_snapshot or {}

    if action == ApprovalDecision.FORWARD:
        return StaffRoleName.PRINCIPAL.value if is_principal else (staff_roles[0] if staff_roles else "staff")

    if action == ApprovalDecision.REQUEST_CHANGES:
        if is_super or is_principal or (set(staff_roles) & set(progress.allowed_roles_now)):
            return (
                StaffRoleName.PRINCIPAL.value
                if is_principal
                else (staff_roles[0] if staff_roles else "staff")
            )
        if StaffRoleName.ADMINISTRATION.value in staff_roles:
            return StaffRoleName.ADMINISTRATION.value
        raise AppError(
            ErrorCode.APPROVAL_STEP_NOT_ALLOWED,
            "Your role cannot request changes on this booking.",
            status_code=status.HTTP_403_FORBIDDEN,
        )

    if action == ApprovalDecision.REJECT:
        reject_by_any = bool(snap.get("reject_by_any", True))
        all_policy_roles = {s.required_role for s in progress.steps}
        if is_super or is_principal:
            return StaffRoleName.PRINCIPAL.value if is_principal else StaffRoleName.SUPER_ADMIN.value
        if reject_by_any and (set(staff_roles) & all_policy_roles):
            matched = sorted(set(staff_roles) & all_policy_roles)
            return matched[0]
        if set(staff_roles) & set(progress.allowed_roles_now):
            matched = sorted(set(staff_roles) & set(progress.allowed_roles_now))
            return matched[0]
        raise AppError(
            ErrorCode.APPROVAL_STEP_NOT_ALLOWED,
            "Your role cannot reject at the current approval step.",
            details={"allowed_roles": list(progress.allowed_roles_now)},
            status_code=status.HTTP_403_FORBIDDEN,
        )

    # APPROVE or APPROVE_WITH_CONDITIONS
    if (
        progress.mode == ApprovalPolicyMode.ANY_ONE.value
        and progress.block_admin_only
        and not is_principal
        and not is_super
    ):
        raise AppError(
            ErrorCode.APPROVAL_STEP_NOT_ALLOWED,
            "Escalation rules block Administration-only approval. Forward to Principal or await Principal decision.",
            details={"block_admin_only": True, "allowed_roles": list(progress.allowed_roles_now)},
            status_code=status.HTTP_403_FORBIDDEN,
        )

    if is_super:
        if StaffRoleName.PRINCIPAL.value in progress.allowed_roles_now:
            return StaffRoleName.PRINCIPAL.value
        return progress.allowed_roles_now[0] if progress.allowed_roles_now else StaffRoleName.SUPER_ADMIN.value

    matching_roles = [r for r in staff_roles if r in progress.allowed_roles_now]
    if matching_roles:
        return matching_roles[0]

    # Single Principal access supersedes standalone Administration steps, including legacy sequential snapshots.
    if is_principal and (
        progress.mode != ApprovalPolicyMode.SEQUENTIAL.value
        or StaffRoleName.ADMINISTRATION.value in progress.allowed_roles_now
    ):
        return StaffRoleName.PRINCIPAL.value

    raise AppError(
        ErrorCode.APPROVAL_STEP_NOT_ALLOWED,
        f"Approval step is currently awaiting: {', '.join(_role_label(r) for r in progress.allowed_roles_now) or 'none'}.",
        details={
            "allowed_roles": list(progress.allowed_roles_now),
            "mode": progress.mode,
            "block_admin_only": progress.block_admin_only,
        },
        status_code=status.HTTP_403_FORBIDDEN,
    )
