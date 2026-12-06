"""Engine construction and the one place that reads driver error details."""

import psycopg
from sqlalchemy import Engine, create_engine
from sqlalchemy.exc import IntegrityError


def make_engine(database_url: str) -> Engine:
    """Build the engine. No connection is opened until the first query."""
    return create_engine(database_url, pool_pre_ping=True)


def violated_constraint(exc: IntegrityError) -> str | None:
    """Name of the constraint that rejected the statement, if the driver reports one."""
    orig = exc.orig
    if isinstance(orig, psycopg.Error):
        return orig.diag.constraint_name
    return None
