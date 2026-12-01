"""Room rules (ROOM-*)."""

import uuid
from collections.abc import Sequence

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from roombooking.db import violated_constraint
from roombooking.errors import RoomNameTakenError, RoomNotFoundError
from roombooking.models import Room
from roombooking.schemas import RoomCreate

ROOM_NAME_CONSTRAINT = "rooms_name_key"


def create_room(session: Session, data: RoomCreate) -> Room:
    room = Room(name=data.name, capacity=data.capacity)
    session.add(room)
    try:
        session.commit()
    except IntegrityError as exc:
        session.rollback()
        # ROOM-2: the unique constraint decides, so two simultaneous creates cannot both win.
        if violated_constraint(exc) == ROOM_NAME_CONSTRAINT:
            raise RoomNameTakenError(data.name) from exc
        raise
    return room


def get_room(session: Session, room_id: uuid.UUID) -> Room:
    room = session.get(Room, room_id)
    if room is None:
        raise RoomNotFoundError(room_id)
    return room


def list_rooms(session: Session) -> Sequence[Room]:
    return session.scalars(select(Room).order_by(Room.name)).all()
