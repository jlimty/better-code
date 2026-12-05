"""Service plumbing: health endpoints, settings, the app factory."""

import pytest
from fastapi.testclient import TestClient

from roombooking.config import ConfigError, Settings, load_settings
from roombooking.main import create_app


def test_svc1_healthz_answers_without_a_database() -> None:
    # Nothing listens on this port; building the app must not connect.
    app = create_app(Settings(database_url="postgresql+psycopg://nobody@127.0.0.1:1/none"))
    assert TestClient(app).get("/healthz").json() == {"status": "ok"}


def test_svc1_readyz_reports_an_unreachable_database_as_503() -> None:
    app = create_app(Settings(database_url="postgresql+psycopg://nobody@127.0.0.1:1/none"))
    response = TestClient(app).get("/readyz")
    assert response.status_code == 503
    assert response.json() == {"detail": "database unavailable"}


def test_svc1_readyz_is_ok_with_a_database(client: TestClient) -> None:
    assert client.get("/readyz").json() == {"status": "ok"}


def test_settings_come_from_the_environment() -> None:
    assert load_settings({"DATABASE_URL": "postgresql+psycopg://x/y"}).database_url.endswith("x/y")


def test_missing_database_url_is_a_clear_error() -> None:
    with pytest.raises(ConfigError, match="DATABASE_URL"):
        load_settings({})


def test_create_app_reads_the_environment(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("DATABASE_URL", "postgresql+psycopg://nobody@127.0.0.1:1/none")
    assert TestClient(create_app()).get("/healthz").status_code == 200
