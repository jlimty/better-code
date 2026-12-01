"""Rooms and bookings, with the constraints that hold the rules.

Revision ID: 0001
Revises:
"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "0001"
down_revision: str | None = None


def upgrade() -> None:
    # btree_gist lets a GiST exclusion constraint compare room_id with "=".
    op.execute("CREATE EXTENSION IF NOT EXISTS btree_gist")
    op.create_table(
        "rooms",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("name", sa.Text(), nullable=False),
        sa.Column("capacity", sa.Integer(), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("name", name="rooms_name_key"),  # ROOM-2
        sa.CheckConstraint("capacity >= 1", name="rooms_capacity_positive"),  # ROOM-1
    )
    op.create_table(
        "bookings",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("room_id", sa.Uuid(), sa.ForeignKey("rooms.id"), nullable=False),
        sa.Column("title", sa.Text(), nullable=False),
        sa.Column("starts_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("ends_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.CheckConstraint("starts_at < ends_at", name="bookings_ends_after_start"),  # BOOK-2
        # BOOK-3, BOOK-4: no two rows for one room may have overlapping
        # half-open [starts_at, ends_at) ranges. Back-to-back is allowed.
        postgresql.ExcludeConstraint(
            (sa.column("room_id"), "="),
            (sa.text("tstzrange(starts_at, ends_at, '[)')"), "&&"),
            name="bookings_no_overlap",
            using="gist",
        ),
    )


def downgrade() -> None:
    op.drop_table("bookings")
    op.drop_table("rooms")
