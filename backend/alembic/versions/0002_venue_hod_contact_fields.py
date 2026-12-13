"""Add department_code and HOD contact columns to venues.

Revision ID: 0002_venue_hod_contact
Revises: 0001_v1_initial
Create Date: 2026-12-13 16:00:00.000000+00:00
"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

revision: str = "0002_venue_hod_contact"
down_revision: str | None = "0001_v1_initial"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("venues", sa.Column("department_code", sa.String(40), nullable=True))
    op.add_column("venues", sa.Column("hod_name", sa.String(120), nullable=True))
    op.add_column("venues", sa.Column("hod_phone", sa.String(32), nullable=True))
    op.add_column("venues", sa.Column("hod_email", sa.String(200), nullable=True))

    op.execute(
        "UPDATE venues SET department_code = 'CSE' "
        "WHERE slug = 'csc-seminar-hall' AND department_code IS NULL"
    )


def downgrade() -> None:
    op.drop_column("venues", "hod_email")
    op.drop_column("venues", "hod_phone")
    op.drop_column("venues", "hod_name")
    op.drop_column("venues", "department_code")
