"""HTTP routes. Rules live in rooms.py and booking.py; this file only translates."""

import logging
import uuid
from collections.abc import Iterator, Sequence
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from sqlalchemy import text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from roombooking import booking, rooms
from roombooking.models import Booking, Room
from roombooking.schemas import BookingCreate, BookingRead, RoomCreate, RoomRead

logger = logging.getLogger(__name__)
router = APIRouter()


def get_session(request: Request) -> Iterator[Session]:
    with request.app.state.session_factory() as session:
        yield session


SessionDep = Annotated[Session, Depends(get_session)]


@router.get("/healthz")
def healthz() -> dict[str, str]:
    """Liveness: the process answers. Does not touch the database."""
    return {"status": "ok"}


@router.get("/readyz")
def readyz(session: SessionDep) -> dict[str, str]:
    """Readiness: the database answers."""
    try:
        session.execute(text("SELECT 1"))
    except OperationalError as exc:
        logger.exception("readiness check failed")
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "database unavailable") from exc
    return {"status": "ok"}


@router.post("/rooms", status_code=status.HTTP_201_CREATED, response_model=RoomRead)
def create_room(data: RoomCreate, session: SessionDep) -> Room:
    return rooms.create_room(session, data)


@router.get("/rooms", response_model=list[RoomRead])
def list_rooms(session: SessionDep) -> Sequence[Room]:
    return rooms.list_rooms(session)


@router.get("/rooms/{room_id}", response_model=RoomRead)
def get_room(room_id: uuid.UUID, session: SessionDep) -> Room:
    return rooms.get_room(session, room_id)


@router.post(
    "/rooms/{room_id}/bookings", status_code=status.HTTP_201_CREATED, response_model=BookingRead
)
def create_booking(room_id: uuid.UUID, data: BookingCreate, session: SessionDep) -> Booking:
    return booking.create_booking(session, room_id, data)


@router.get("/rooms/{room_id}/bookings", response_model=list[BookingRead])
def list_bookings(room_id: uuid.UUID, session: SessionDep) -> Sequence[Booking]:
    return booking.list_bookings(session, room_id)


@router.get("/bookings/{booking_id}", response_model=BookingRead)
def get_booking(booking_id: uuid.UUID, session: SessionDep) -> Booking:
    return booking.get_booking(session, booking_id)


@router.delete("/bookings/{booking_id}", status_code=status.HTTP_204_NO_CONTENT)
def cancel_booking(booking_id: uuid.UUID, session: SessionDep) -> Response:
    booking.cancel_booking(session, booking_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
