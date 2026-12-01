"""Booking rules, written from docs/spec.md (BOOK-*). Concurrency is in test_concurrency.py."""

import uuid
from datetime import UTC, datetime

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, sessionmaker

from roombooking.booking import create_booking
from roombooking.schemas import BookingCreate
from tests.conftest import booking_body, create_room, unknown_id

NINE = "2030-03-04T09:00:00Z"
TEN = "2030-03-04T10:00:00Z"
ELEVEN = "2030-03-04T11:00:00Z"
NOON = "2030-03-04T12:00:00Z"


def book(client: TestClient, room_id: str, starts_at: str, ends_at: str) -> int:
    return client.post(
        f"/rooms/{room_id}/bookings", json=booking_body(starts_at, ends_at)
    ).status_code


def test_book1_create_returns_the_booking(client: TestClient, room_id: str) -> None:
    response = client.post(f"/rooms/{room_id}/bookings", json=booking_body(NINE, TEN, "  Standup "))
    assert response.status_code == 201
    body = response.json()
    assert body == {
        "id": body["id"],
        "room_id": room_id,
        "title": "Standup",
        "starts_at": NINE,
        "ends_at": TEN,
    }
    assert client.get(f"/bookings/{body['id']}").json() == body


def test_book1_times_are_instants_returned_in_utc(client: TestClient, room_id: str) -> None:
    response = client.post(
        f"/rooms/{room_id}/bookings",
        json=booking_body("2030-03-04T18:00:00+09:00", "2030-03-04T19:00:00+09:00"),
    )
    assert response.status_code == 201
    assert response.json()["starts_at"] == NINE
    assert response.json()["ends_at"] == TEN
    # The same instant written with another offset is the same slot (BOOK-3).
    assert book(client, room_id, "2030-03-04T04:00:00-05:00", "2030-03-04T05:00:00-05:00") == 409


@pytest.mark.parametrize(
    ("starts_at", "ends_at"),
    [
        ("2030-03-04T09:00:00", TEN),  # no offset on the start
        (NINE, "2030-03-04T10:00:00"),  # no offset on the end
        ("not a time", TEN),
    ],
)
def test_book1_rejects_times_without_an_offset(
    client: TestClient, room_id: str, starts_at: str, ends_at: str
) -> None:
    assert book(client, room_id, starts_at, ends_at) == 422
    assert client.get(f"/rooms/{room_id}/bookings").json() == []


@pytest.mark.parametrize(
    "payload",
    [
        {"starts_at": NINE, "ends_at": TEN},
        {"title": "", "starts_at": NINE, "ends_at": TEN},
        {"title": "x" * 201, "starts_at": NINE, "ends_at": TEN},
        {"title": "Planning", "starts_at": NINE},
        {"title": "Planning", "starts_at": NINE, "ends_at": TEN, "room_id": str(uuid.uuid4())},
    ],
)
def test_book1_rejects_invalid_body(
    client: TestClient, room_id: str, payload: dict[str, object]
) -> None:
    assert client.post(f"/rooms/{room_id}/bookings", json=payload).status_code == 422


def test_book2_rejects_end_before_start(client: TestClient, room_id: str) -> None:
    assert book(client, room_id, TEN, NINE) == 422


def test_book2_rejects_zero_length(client: TestClient, room_id: str) -> None:
    assert book(client, room_id, NINE, NINE) == 422


def test_book2_accepts_the_shortest_interval(client: TestClient, room_id: str) -> None:
    assert book(client, room_id, NINE, "2030-03-04T09:00:00.000001Z") == 201


def test_book2_database_refuses_a_backwards_interval(
    session_factory: sessionmaker[Session], room_id: str
) -> None:
    # Bypasses request validation: the CHECK constraint is the second line of
    # defence, and its error must not be reported as a booking conflict.
    data = BookingCreate.model_construct(
        title="Backwards",
        starts_at=datetime(2030, 3, 4, 10, tzinfo=UTC),
        ends_at=datetime(2030, 3, 4, 9, tzinfo=UTC),
    )
    with session_factory() as session, pytest.raises(IntegrityError, match="ends_after_start"):
        create_booking(session, uuid.UUID(room_id), data)


@pytest.mark.parametrize(
    ("starts_at", "ends_at"),
    [
        (TEN, ELEVEN),  # the same slot
        ("2030-03-04T09:30:00Z", "2030-03-04T10:30:00Z"),  # overlaps the start
        ("2030-03-04T10:30:00Z", "2030-03-04T11:30:00Z"),  # overlaps the end
        ("2030-03-04T10:15:00Z", "2030-03-04T10:45:00Z"),  # inside
        (NINE, NOON),  # around
        ("2030-03-04T10:59:59.999999Z", NOON),  # overlaps by one microsecond
    ],
)
def test_book3_rejects_overlap(
    client: TestClient, room_id: str, starts_at: str, ends_at: str
) -> None:
    assert book(client, room_id, TEN, ELEVEN) == 201
    response = client.post(f"/rooms/{room_id}/bookings", json=booking_body(starts_at, ends_at))
    assert response.status_code == 409
    assert response.json() == {"detail": "the room is already booked for part of this time"}
    assert len(client.get(f"/rooms/{room_id}/bookings").json()) == 1


def test_book3_back_to_back_bookings_are_allowed(client: TestClient, room_id: str) -> None:
    assert book(client, room_id, TEN, ELEVEN) == 201
    assert book(client, room_id, NINE, TEN) == 201  # ends when the other starts
    assert book(client, room_id, ELEVEN, NOON) == 201  # starts when the other ends


def test_book3_same_time_in_another_room_is_allowed(client: TestClient, room_id: str) -> None:
    other = create_room(client, "Borealis")
    assert book(client, room_id, TEN, ELEVEN) == 201
    assert book(client, other, TEN, ELEVEN) == 201


def test_book5_unknown_room_is_not_found(client: TestClient) -> None:
    assert book(client, unknown_id(), TEN, ELEVEN) == 404
    assert client.get(f"/rooms/{unknown_id()}/bookings").status_code == 404


def test_book5_unknown_booking_is_not_found(client: TestClient) -> None:
    assert client.get(f"/bookings/{unknown_id()}").status_code == 404


def test_book6_list_is_ordered_by_start_and_scoped_to_the_room(
    client: TestClient, room_id: str
) -> None:
    other = create_room(client, "Borealis")
    assert book(client, room_id, ELEVEN, NOON) == 201
    assert book(client, room_id, NINE, TEN) == 201
    assert book(client, other, TEN, ELEVEN) == 201
    starts = [b["starts_at"] for b in client.get(f"/rooms/{room_id}/bookings").json()]
    assert starts == [NINE, ELEVEN]


def test_book7_cancel_frees_the_slot(client: TestClient, room_id: str) -> None:
    created = client.post(f"/rooms/{room_id}/bookings", json=booking_body(TEN, ELEVEN)).json()
    response = client.delete(f"/bookings/{created['id']}")
    assert response.status_code == 204
    assert response.content == b""
    assert client.get(f"/bookings/{created['id']}").status_code == 404
    assert book(client, room_id, TEN, ELEVEN) == 201


def test_book7_cancel_unknown_booking_is_not_found(client: TestClient, room_id: str) -> None:
    created = client.post(f"/rooms/{room_id}/bookings", json=booking_body(TEN, ELEVEN)).json()
    assert client.delete(f"/bookings/{created['id']}").status_code == 204
    assert client.delete(f"/bookings/{created['id']}").status_code == 404
    assert client.delete(f"/bookings/{unknown_id()}").status_code == 404
