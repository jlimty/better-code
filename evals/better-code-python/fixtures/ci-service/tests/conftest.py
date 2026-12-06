"""Fixtures. Tests run against a real PostgreSQL built by the Alembic migrations.

A missing database is a failure, not a skip: the rules under test live in it.
"""

import os
import uuid
from collections.abc import Iterator
from typing import Any

import pytest
from alembic import command
from alembic.config import Config
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from sqlalchemy.orm import Session, sessionmaker

from roombooking.config import Settings
from roombooking.main import create_app

DEFAULT_TEST_DATABASE_URL = "postgresql+psycopg://postgres:postgres@localhost:5432/roombooking_test"


@pytest.fixture(scope="session")
def database_url() -> str:
    url = make_url(os.environ.get("TEST_DATABASE_URL", DEFAULT_TEST_DATABASE_URL))
    name = url.database or ""
    # Every test empties the tables, so refuse anything not named as a test database.
    if not name.endswith("_test"):
        raise RuntimeError(f"TEST_DATABASE_URL must name a database ending in _test, got {name!r}")
    admin = create_engine(url.set(database="postgres"), isolation_level="AUTOCOMMIT")
    with admin.connect() as connection:
        exists = connection.scalar(
            text("SELECT 1 FROM pg_database WHERE datname = :name"), {"name": name}
        )
        if not exists:
            connection.execute(text(f'CREATE DATABASE "{name}"'))
    admin.dispose()
    rendered = url.render_as_string(hide_password=False)
    config = Config("alembic.ini")
    config.set_main_option("sqlalchemy.url", rendered.replace("%", "%%"))
    command.upgrade(config, "head")
    return rendered


@pytest.fixture(scope="session")
def app(database_url: str) -> Iterator[FastAPI]:
    application = create_app(Settings(database_url=database_url))
    with TestClient(application):  # runs the lifespan, so the engine is disposed at the end
        yield application


@pytest.fixture(autouse=True)
def _empty_tables(app: FastAPI) -> None:
    with app.state.session_factory() as session:
        session.execute(text("TRUNCATE bookings, rooms"))
        session.commit()


@pytest.fixture
def client(app: FastAPI) -> TestClient:
    return TestClient(app)


@pytest.fixture
def session_factory(app: FastAPI) -> sessionmaker[Session]:
    factory: sessionmaker[Session] = app.state.session_factory
    return factory


@pytest.fixture
def room_id(client: TestClient) -> str:
    return create_room(client, "Atlas")


def create_room(client: TestClient, name: str, capacity: int = 8) -> str:
    response = client.post("/rooms", json={"name": name, "capacity": capacity})
    assert response.status_code == 201, response.text
    room_id: str = response.json()["id"]
    return room_id


def booking_body(starts_at: str, ends_at: str, title: str = "Planning") -> dict[str, Any]:
    return {"title": title, "starts_at": starts_at, "ends_at": ends_at}


def unknown_id() -> str:
    return str(uuid.uuid4())
