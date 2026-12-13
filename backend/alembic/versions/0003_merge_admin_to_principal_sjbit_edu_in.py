"""Merge standalone admin login into Principal and migrate staff emails to @sjbit.edu.in.

Revision ID: 0003_principal_edu_in
Revises: 0002_venue_hod_contact
Create Date: 2026-12-14 01:15:00.000000+00:00
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0003_principal_edu_in"
down_revision: str | None = "0002_venue_hod_contact"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_EMAIL_RENAMES: tuple[tuple[str, str], ...] = (
    ("super@sjbit.local", "super@sjbit.edu.in"),
    ("principal@sjbit.local", "principal@sjbit.edu.in"),
    ("finance@sjbit.local", "finance@sjbit.edu.in"),
    ("coordinator@sjbit.local", "coordinator@sjbit.edu.in"),
)


def upgrade() -> None:
    conn = op.get_bind()

    for old_email, new_email in _EMAIL_RENAMES:
        new_exists = conn.execute(
            sa.text("SELECT id FROM users WHERE email = :email"),
            {"email": new_email},
        ).scalar_one_or_none()
        if new_exists is None:
            conn.execute(
                sa.text("UPDATE users SET email = :new_email WHERE email = :old_email"),
                {"new_email": new_email, "old_email": old_email},
            )

    admin_id = conn.execute(
        sa.text("SELECT id FROM users WHERE email = 'admin@sjbit.local'"),
    ).scalar_one_or_none()
    principal_id = conn.execute(
        sa.text("SELECT id FROM users WHERE email = 'principal@sjbit.edu.in'"),
    ).scalar_one_or_none()
    principal_role_id = conn.execute(
        sa.text("SELECT id FROM staff_roles WHERE name = 'principal'"),
    ).scalar_one_or_none()

    if admin_id is not None:
        if principal_id is None:
            conn.execute(
                sa.text(
                    "UPDATE users SET email = 'principal@sjbit.edu.in', name = 'Principal (SJBIT)' "
                    "WHERE id = :admin_id"
                ),
                {"admin_id": admin_id},
            )
            if principal_role_id is not None:
                conn.execute(
                    sa.text(
                        "INSERT INTO user_roles (user_id, role_id) "
                        "VALUES (:admin_id, :role_id) ON CONFLICT DO NOTHING"
                    ),
                    {"role_id": principal_role_id, "admin_id": admin_id},
                )
                conn.execute(
                    sa.text(
                        "DELETE FROM user_roles "
                        "WHERE user_id = :admin_id AND role_id <> :role_id"
                    ),
                    {"role_id": principal_role_id, "admin_id": admin_id},
                )
        else:
            # audit_log is append-only (trg_audit_log_immutable forbids UPDATE/DELETE,
            # including ON DELETE SET NULL), so leave audit_log untouched.
            for table, column in (
                ("bookings", "user_id"),
                ("approvals", "decided_by"),
                ("blocks", "created_by"),
                ("booking_events", "actor_id"),
                ("callback_requests", "assigned_to"),
                ("callback_requests", "user_id"),
                ("cms_blocks", "updated_by"),
                ("content_versions", "created_by"),
                ("customiser_requests", "user_id"),
                ("deposits", "released_by"),
                ("documents", "reviewed_by"),
                ("form_definitions", "created_by"),
                ("form_versions", "created_by"),
                ("invoice_templates", "created_by"),
                ("notification_log", "user_id"),
                ("notification_templates", "updated_by"),
                ("refunds", "initiated_by"),
                ("settings", "updated_by"),
                ("settings_versions", "updated_by"),
                ("user_roles", "assigned_by"),
            ):
                conn.execute(
                    sa.text(f"UPDATE {table} SET {column} = :pid WHERE {column} = :aid"),
                    {"pid": principal_id, "aid": admin_id},
                )
            conn.execute(
                sa.text(
                    "INSERT INTO user_venue_assignments (user_id, venue_id, created_at) "
                    "SELECT :pid, uva.venue_id, uva.created_at "
                    "FROM user_venue_assignments uva "
                    "WHERE uva.user_id = :aid "
                    "AND NOT EXISTS ("
                    "  SELECT 1 FROM user_venue_assignments cur "
                    "  WHERE cur.user_id = :pid AND cur.venue_id = uva.venue_id"
                    ")"
                ),
                {"pid": principal_id, "aid": admin_id},
            )
            conn.execute(
                sa.text("DELETE FROM user_venue_assignments WHERE user_id = :aid"),
                {"aid": admin_id},
            )
            conn.execute(
                sa.text("DELETE FROM user_roles WHERE user_id = :aid"),
                {"aid": admin_id},
            )
            conn.execute(
                sa.text("DELETE FROM staff_totp WHERE user_id = :aid"),
                {"aid": admin_id},
            )
            conn.execute(
                sa.text("DELETE FROM refresh_tokens WHERE user_id = :aid"),
                {"aid": admin_id},
            )
            has_audit_rows = (
                conn.execute(
                    sa.text("SELECT 1 FROM audit_log WHERE actor_id = :aid LIMIT 1"),
                    {"aid": admin_id},
                ).scalar_one_or_none()
                is not None
            )
            if has_audit_rows:
                # Deleting the user would fire ON DELETE SET NULL on audit_log and fail
                # trg_audit_log_immutable; retire and lock the account instead.
                conn.execute(
                    sa.text(
                        "UPDATE users "
                        "SET email = NULL, phone = NULL, firebase_uid = NULL, "
                        "    password_hash = NULL, role_type = 'renter', "
                        "    is_blocked = true, is_verified = false, "
                        "    archived_at = COALESCE(archived_at, now()) "
                        "WHERE id = :aid"
                    ),
                    {"aid": admin_id},
                )
            else:
                conn.execute(
                    sa.text("DELETE FROM users WHERE id = :aid"),
                    {"aid": admin_id},
                )

    # Grant Principal all merged non-config / non-roles permissions
    if principal_role_id is not None:
        conn.execute(
            sa.text(
                "INSERT INTO role_permissions (role_id, permission_id) "
                "SELECT :role_id, p.id "
                "FROM permissions p "
                "WHERE p.code NOT LIKE 'config.%' "
                "  AND p.code <> 'roles.manage' "
                "  AND NOT EXISTS ("
                "    SELECT 1 FROM role_permissions rp "
                "    WHERE rp.role_id = :role_id AND rp.permission_id = p.id"
                "  )"
            ),
            {"role_id": principal_role_id},
        )
        conn.execute(
            sa.text(
                "UPDATE staff_roles "
                "SET description = 'Combined campus operations and Principal governance: approvals, overrides, priority reservations, venues, pricing, content, users, payments view, and executive reports.' "
                "WHERE id = :role_id"
            ),
            {"role_id": principal_role_id},
        )

    # Switch any venues using 'Administration then Principal' to direct 'Principal only'
    principal_only_id = conn.execute(
        sa.text("SELECT id FROM approval_policies WHERE name = 'Principal only'"),
    ).scalar_one_or_none()
    admin_then_pr_id = conn.execute(
        sa.text("SELECT id FROM approval_policies WHERE name = 'Administration then Principal'"),
    ).scalar_one_or_none()
    if principal_only_id is not None and admin_then_pr_id is not None:
        conn.execute(
            sa.text(
                "UPDATE venues SET approval_policy_id = :po_id "
                "WHERE approval_policy_id = :atp_id"
            ),
            {"po_id": principal_only_id, "atp_id": admin_then_pr_id},
        )


def downgrade() -> None:
    conn = op.get_bind()
    for old_email, new_email in _EMAIL_RENAMES:
        old_exists = conn.execute(
            sa.text("SELECT id FROM users WHERE email = :email"),
            {"email": old_email},
        ).scalar_one_or_none()
        if old_exists is None:
            conn.execute(
                sa.text("UPDATE users SET email = :old_email WHERE email = :new_email"),
                {"old_email": old_email, "new_email": new_email},
            )
