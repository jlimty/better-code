"""Domain errors. The API layer maps each one to a status code."""


class RoomNotFoundError(Exception):
    """No room has this id."""


class RoomNameTakenError(Exception):
    """Another room already has this name (ROOM-2)."""


class BookingNotFoundError(Exception):
    """No booking has this id."""


class BookingConflictError(Exception):
    """The room is already booked for part of the requested time (BOOK-3)."""
