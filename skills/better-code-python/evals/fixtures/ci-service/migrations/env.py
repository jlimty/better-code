"""Alembic environment. The URL is DATABASE_URL, or set by the caller (tests)."""

from alembic import context
from sqlalchemy import create_engine

from roombooking.config import load_settings
from roombooking.models import Base

target_metadata = Base.metadata


def run_migrations() -> None:
    url = context.config.get_main_option("sqlalchemy.url") or load_settings().database_url
    engine = create_engine(url)
    with engine.connect() as connection:
        context.configure(connection=connection, target_metadata=target_metadata)
        with context.begin_transaction():
            context.run_migrations()
    engine.dispose()


run_migrations()
