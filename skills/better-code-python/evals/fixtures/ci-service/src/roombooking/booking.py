"""Booking rules (BOOK-*). Critical module: see [[tool.critical-coverage]] in pyproject.toml.

The no-overlap rule is held by the exclusion constraint `bookings_no_overlap`
in the database (docs/adr/0001). Nothing here checks for an overlap in Python:
a "look, then insert" would let two simultaneous requests both pass the look.
"""

import uuid
from collections.abc import Sequence

from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from roombooking.db import violated_constraint
from roombooking.errors import BookingConflictError, BookingNotFoundError, RoomNotFoundError
from roombooking.models import Booking, Room
from roombooking.schemas import BookingCreate

BOOKING_OVERLAP_CONSTRAINT = "bookings_no_overlap"


def create_booking(session: Session, room_id: uuid.UUID, data: BookingCreate) -> Booking:
    # Row lock on the room: concurrent writers for one room queue here instead
    # of deadlocking inside the constraint check (BOOK-4). It orders them; the
    # exclusion constraint stays the guarantee. Released by commit or rollback.
    locked = session.scalar(select(Room.id).where(Room.id == room_id).with_for_update())
    if locked is None:
        raise RoomNotFoundError(room_id)
    booking = Booking(
        room_id=room_id, title=data.title, starts_at=data.starts_at, ends_at=data.ends_at
    )
    session.add(booking)
    try:
        session.commit()
    except IntegrityError as exc:
        session.rollback()
        if violated_constraint(exc) == BOOKING_OVERLAP_CONSTRAINT:
            raise BookingConflictError(room_id) from exc
        raise
    return booking


def get_booking(session: Session, booking_id: uuid.UUID) -> Booking:
    booking = session.get(Booking, booking_id)
    if booking is None:
        raise BookingNotFoundError(booking_id)
    return booking


def list_bookings(session: Session, room_id: uuid.UUID) -> Sequence[Booking]:
    if session.get(Room, room_id) is None:
        raise RoomNotFoundError(room_id)
    query = select(Booking).where(Booking.room_id == room_id).order_by(Booking.starts_at)
    return session.scalars(query).all()


def cancel_booking(session: Session, booking_id: uuid.UUID) -> None:
    # One DELETE statement: of two simultaneous cancels, exactly one sees the row.
    deleted = session.scalar(delete(Booking).where(Booking.id == booking_id).returning(Booking.id))
    session.commit()
    if deleted is None:
        raise BookingNotFoundError(booking_id)
