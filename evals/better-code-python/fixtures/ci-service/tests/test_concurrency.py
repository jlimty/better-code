"""BOOK-4: the no-overlap rule holds when requests arrive at the same time.

Each test releases its threads together with a barrier, so the requests are in
flight at once on separate database connections. One green run proves nothing
about a race: `make test-race` runs this file 20 times.
"""

import itertools
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from threading import Barrier
from typing import Any

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from roombooking.booking import create_booking
from roombooking.errors import BookingConflictError
from roombooking.models import Room
from roombooking.schemas import BookingCreate
from tests.conftest import booking_body, create_room

WORKERS = 12
CONTENDED_WORKERS = 32
CONTENDED_ROUNDS = 12
DAY = datetime(2030, 3, 4, 9, tzinfo=UTC)


def at(minutes: int) -> str:
    return (DAY + timedelta(minutes=minutes)).isoformat()


def post_together(client: TestClient, requests: list[tuple[str, dict[str, Any]]]) -> list[int]:
    """Send every (room_id, body) at the same moment; return the status codes in order."""
    barrier = Barrier(len(requests))

    def send(request: tuple[str, dict[str, Any]]) -> int:
        room_id, body = request
        barrier.wait(timeout=10)
        return client.post(f"/rooms/{room_id}/bookings", json=body).status_code

    with ThreadPoolExecutor(len(requests)) as pool:
        return list(pool.map(send, requests))


def bookings(client: TestClient, room_id: str) -> list[dict[str, Any]]:
    result: list[dict[str, Any]] = client.get(f"/rooms/{room_id}/bookings").json()
    return result


def test_book4_same_slot_requested_at_once_is_booked_once(client: TestClient, room_id: str) -> None:
    statuses = post_together(client, [(room_id, booking_body(at(0), at(60)))] * WORKERS)
    assert sorted(statuses) == [201] + [409] * (WORKERS - 1)
    assert len(bookings(client, room_id)) == 1


def test_book4_staggered_overlapping_requests_never_overlap(
    client: TestClient, room_id: str
) -> None:
    # Hour-long requests starting every 20 minutes: each overlaps its
    # neighbours, and different orders of arrival accept different subsets.
    requests = [(room_id, booking_body(at(20 * i), at(20 * i + 60))) for i in range(WORKERS)]
    statuses = post_together(client, requests)
    assert set(statuses) <= {201, 409}  # in particular no 500 from a deadlock
    accepted = bookings(client, room_id)
    assert len(accepted) == statuses.count(201) >= 1
    for earlier, later in itertools.pairwise(accepted):  # ordered by start
        assert earlier["ends_at"] <= later["starts_at"]
    # Nothing that still fits was turned away: every refused request overlaps an accepted one.
    for (_, body), code in zip(requests, statuses, strict=True):
        if code == 409:
            start, end = (
                datetime.fromisoformat(body["starts_at"]),
                datetime.fromisoformat(body["ends_at"]),
            )
            assert any(
                datetime.fromisoformat(b["starts_at"]) < end
                and start < datetime.fromisoformat(b["ends_at"])
                for b in accepted
            )


def test_book4_back_to_back_requests_at_once_all_succeed(client: TestClient, room_id: str) -> None:
    requests = [(room_id, booking_body(at(30 * i), at(30 * i + 30))) for i in range(WORKERS)]
    assert post_together(client, requests) == [201] * WORKERS
    assert len(bookings(client, room_id)) == WORKERS


def test_book4_same_slot_in_different_rooms_at_once_all_succeed(client: TestClient) -> None:
    rooms = [create_room(client, f"Room {i}") for i in range(WORKERS)]
    requests = [(room, booking_body(at(0), at(60))) for room in rooms]
    assert post_together(client, requests) == [201] * WORKERS


def test_book4_contended_writers_queue_instead_of_deadlocking(database_url: str) -> None:
    """Many overlapping writers for one room end as created or conflict, never as an error.

    Without the row lock on the room in create_booking, PostgreSQL resolves
    some of these races by aborting a transaction with a deadlock error, which
    would reach the client as a 500. Measured without the lock: about one
    deadlock per round at this size, so 12 rounds make a miss very unlikely.
    """
    engine = create_engine(database_url, pool_size=CONTENDED_WORKERS)
    factory = sessionmaker(engine, expire_on_commit=False)

    def attempt(room_id: uuid.UUID, barrier: Barrier, i: int) -> str:
        data = BookingCreate(
            title="Contended",
            starts_at=DAY + timedelta(minutes=20 * i),
            ends_at=DAY + timedelta(minutes=20 * i + 60),
        )
        barrier.wait(timeout=10)
        with factory() as session:
            try:
                create_booking(session, room_id, data)
            except BookingConflictError:
                return "conflict"
            return "created"

    try:
        for round_number in range(CONTENDED_ROUNDS):
            with factory() as session:
                room = Room(name=f"Contended {round_number}", capacity=4)
                session.add(room)
                session.commit()
            barrier = Barrier(CONTENDED_WORKERS)
            with ThreadPoolExecutor(CONTENDED_WORKERS) as pool:
                futures = [
                    pool.submit(attempt, room.id, barrier, i) for i in range(CONTENDED_WORKERS)
                ]
                errors = [f.exception() for f in futures if f.exception() is not None]
                outcomes = [f.result() for f in futures if f.exception() is None]
            if errors:
                pytest.fail(
                    f"round {round_number}: {len(errors)} writers failed, first: {errors[0]!r}"
                )
            assert outcomes.count("created") >= 1
    finally:
        engine.dispose()
