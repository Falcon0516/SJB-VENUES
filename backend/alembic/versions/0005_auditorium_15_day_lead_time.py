"""Require Main Auditorium bookings at least 15 days (360 hours) in advance.

Revision ID: 0005_auditorium_15d_lead
Revises: 0004_sync_org_ind_rates
Create Date: 2026-12-24 23:08:00.000000+05:30
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0005_auditorium_15d_lead"
down_revision: str | None = "0004_sync_org_ind_rates"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    conn = op.get_bind()
    conn.execute(
        sa.text(
            """
            UPDATE venues
            SET min_lead_hours = 360,
                updated_at     = now()
            WHERE slug = 'main-auditorium'
              AND min_lead_hours <> 360
            """
        )
    )


def downgrade() -> None:
    conn = op.get_bind()
    conn.execute(
        sa.text(
            """
            UPDATE venues
            SET min_lead_hours = 48,
                updated_at     = now()
            WHERE slug = 'main-auditorium'
              AND min_lead_hours = 360
            """
        )
    )
