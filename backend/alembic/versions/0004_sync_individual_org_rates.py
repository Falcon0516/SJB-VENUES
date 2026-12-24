"""Sync external_individual rate cards to match external_organisation and zero cleaning fees.

Revision ID: 0004_sync_org_ind_rates
Revises: 0003_principal_edu_in
Create Date: 2026-12-24 22:45:00.000000+05:30
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0004_sync_org_ind_rates"
down_revision: str | None = "0003_principal_edu_in"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    conn = op.get_bind()

    # Mirror every venue's Organisation rate card onto its Individual rate card.
    conn.execute(
        sa.text(
            """
            UPDATE rate_cards AS ind
            SET hourly_paise   = org.hourly_paise,
                half_day_paise = org.half_day_paise,
                full_day_paise = org.full_day_paise,
                updated_at     = now()
            FROM rate_cards AS org
            WHERE ind.venue_id = org.venue_id
              AND org.renter_category = 'external_organisation'
              AND ind.renter_category = 'external_individual'
              AND org.archived_at IS NULL
              AND ind.archived_at IS NULL
              AND (
                    ind.hourly_paise   IS DISTINCT FROM org.hourly_paise
                 OR ind.half_day_paise IS DISTINCT FROM org.half_day_paise
                 OR ind.full_day_paise IS DISTINCT FROM org.full_day_paise
              )
            """
        )
    )

    # Remove cleaning fees across all venues (half-day and full-day rates only, + GST).
    conn.execute(
        sa.text(
            """
            UPDATE venues
            SET cleaning_fee_paise = 0,
                updated_at         = now()
            WHERE cleaning_fee_paise <> 0
            """
        )
    )


def downgrade() -> None:
    # Data normalization cannot safely reconstruct prior per-venue manual overrides.
    pass
