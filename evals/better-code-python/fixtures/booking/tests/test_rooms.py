"""Room rules, written from docs/spec.md (ROOM-*)."""

from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

import pytest
from fastapi.testclient import TestClient

from tests.conftest import create_room, unknown_id


def test_room1_create_returns_the_room(client: TestClient) -> None:
    response = client.post("/rooms", json={"name": "  Atlas  ", "capacity": 8})
    assert response.status_code == 201
    body = response.json()
    assert body["name"] == "Atlas"  # surrounding whitespace is trimmed
    assert body["capacity"] == 8
    assert client.get(f"/rooms/{body['id']}").json() == body


@pytest.mark.parametrize(
    "payload",
    [
        {"name": "", "capacity": 8},
        {"name": "   ", "capacity": 8},
        {"name": "x" * 101, "capacity": 8},
        {"name": "Atlas", "capacity": 0},
        {"name": "Atlas", "capacity": 10_001},
        {"name": "Atlas"},
        {"name": "Atlas", "capacity": 8, "floor": 3},
    ],
)
def test_room1_rejects_invalid_room(client: TestClient, payload: dict[str, object]) -> None:
    assert client.post("/rooms", json=payload).status_code == 422
    assert client.get("/rooms").json() == []


@pytest.mark.parametrize(
    "payload", [{"name": "x" * 100, "capacity": 1}, {"name": "y", "capacity": 10_000}]
)
def test_room1_accepts_boundary_values(client: TestClient, payload: dict[str, object]) -> None:
    assert client.post("/rooms", json=payload).status_code == 201


def test_room2_duplicate_name_is_a_conflict(client: TestClient) -> None:
    create_room(client, "Atlas")
    response = client.post("/rooms", json={"name": "Atlas", "capacity": 2})
    assert response.status_code == 409
    assert len(client.get("/rooms").json()) == 1


def test_room2_simultaneous_duplicates_create_one_room(client: TestClient) -> None:
    workers = 8
    barrier = Barrier(workers)

    def attempt(_: int) -> int:
        barrier.wait(timeout=10)
        return client.post("/rooms", json={"name": "Atlas", "capacity": 4}).status_code

    with ThreadPoolExecutor(workers) as pool:
        statuses = sorted(pool.map(attempt, range(workers)))
    assert statuses == [201] + [409] * (workers - 1)
    assert len(client.get("/rooms").json()) == 1


def test_room3_list_is_ordered_by_name(client: TestClient) -> None:
    for name in ("Borealis", "Atlas", "Cirrus"):
        create_room(client, name)
    assert [room["name"] for room in client.get("/rooms").json()] == ["Atlas", "Borealis", "Cirrus"]


def test_room3_unknown_room_is_not_found(client: TestClient) -> None:
    assert client.get(f"/rooms/{unknown_id()}").status_code == 404
