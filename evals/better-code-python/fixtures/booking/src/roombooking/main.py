"""Application factory: `uvicorn --factory roombooking.main:create_app`."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, status
from fastapi.responses import JSONResponse
from sqlalchemy.orm import sessionmaker

from roombooking.api import router
from roombooking.config import Settings, load_settings
from roombooking.db import make_engine
from roombooking.errors import (
    BookingConflictError,
    BookingNotFoundError,
    RoomNameTakenError,
    RoomNotFoundError,
)

_ERROR_RESPONSES: dict[type[Exception], tuple[int, str]] = {
    RoomNotFoundError: (status.HTTP_404_NOT_FOUND, "room not found"),
    BookingNotFoundError: (status.HTTP_404_NOT_FOUND, "booking not found"),
    RoomNameTakenError: (status.HTTP_409_CONFLICT, "a room with this name already exists"),
    BookingConflictError: (
        status.HTTP_409_CONFLICT,
        "the room is already booked for part of this time",
    ),
}


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings if settings is not None else load_settings()
    engine = make_engine(settings.database_url)

    @asynccontextmanager
    async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
        yield
        engine.dispose()

    app = FastAPI(title="Room booking", version="0.1.0", lifespan=lifespan)
    app.state.session_factory = sessionmaker(engine, expire_on_commit=False)
    app.include_router(router)

    for error_type, (status_code, detail) in _ERROR_RESPONSES.items():

        def handler(
            _request: Request, _exc: Exception, status_code: int = status_code, detail: str = detail
        ) -> JSONResponse:
            return JSONResponse(status_code=status_code, content={"detail": detail})

        app.add_exception_handler(error_type, handler)

    return app
