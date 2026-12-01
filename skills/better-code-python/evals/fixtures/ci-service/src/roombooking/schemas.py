"""Request and response bodies, and the validation rules that need no database."""

import uuid
from datetime import UTC, datetime
from typing import Annotated, Self

from pydantic import (
    AwareDatetime,
    BaseModel,
    ConfigDict,
    Field,
    PlainSerializer,
    StringConstraints,
    model_validator,
)

RoomName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
BookingTitle = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
]

# BOOK-1: responses give instants in UTC, whatever offset the request or the
# database session used.
UtcDatetime = Annotated[datetime, PlainSerializer(lambda value: value.astimezone(UTC))]


class RoomCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: RoomName
    capacity: int = Field(ge=1, le=10_000)


class RoomRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    name: str
    capacity: int


class BookingCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    title: BookingTitle
    # BOOK-1: an instant needs an offset; a naive time is rejected, not guessed.
    starts_at: AwareDatetime
    ends_at: AwareDatetime

    @model_validator(mode="after")
    def _ends_after_start(self) -> Self:
        # BOOK-2: an empty or backwards interval is not a booking.
        if self.ends_at <= self.starts_at:
            raise ValueError("ends_at must be after starts_at")
        return self


class BookingRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    room_id: uuid.UUID
    title: str
    starts_at: UtcDatetime
    ends_at: UtcDatetime
