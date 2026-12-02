# Specification

The behaviour of the service, as numbered rules. Tests are written from these rules and name them. A change in behaviour changes this file in the same pull request. IDs are never reused or renumbered.

All request and response bodies are JSON. Instants in responses are ISO 8601 in UTC (`2030-01-07T09:00:00.000Z`).

## Rooms

| ID     | Rule                                                                                                                                                                                                                                   |
| ------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ROOM-1 | `POST /rooms` with `{ name, capacity }` creates a room and answers 201 with `{ id, name, capacity, createdAt }`. `name` is trimmed and is 1 to 100 characters; `capacity` is an integer from 1 to 10 000. Unknown fields are rejected. |
| ROOM-2 | Room names are unique. A duplicate answers 409 `room_name_taken`, including when both requests arrive at the same time.                                                                                                                |
| ROOM-3 | `GET /rooms` answers 200 with `{ rooms }`, ordered by name.                                                                                                                                                                            |
| ROOM-4 | `GET /rooms/:roomId` answers 200 with the room, or 404 `room_not_found`.                                                                                                                                                               |

## Bookings

| ID     | Rule                                                                                                                                                                                                                                                                                                                                                                                            |
| ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| BOOK-1 | `POST /rooms/:roomId/bookings` with `{ title, bookedBy, startsAt, endsAt }` creates a booking and answers 201 with `{ id, roomId, title, bookedBy, startsAt, endsAt, createdAt }`. `title` and `bookedBy` are trimmed and are 1 to 200 characters. `startsAt` and `endsAt` are ISO 8601 date-times that carry `Z` or a UTC offset; a time without one is rejected. Unknown fields are rejected. |
| BOOK-2 | A booking is the half-open interval `[startsAt, endsAt)`. `endsAt` is after `startsAt`, compared as instants, and the booking lasts at most 24 hours. Otherwise 400.                                                                                                                                                                                                                            |
| BOOK-3 | Two bookings for the same room never overlap. A request that would overlap answers 409 `booking_overlap` and stores nothing. A booking that ends exactly when another starts does not overlap it. Bookings in different rooms never conflict.                                                                                                                                                   |
| BOOK-4 | BOOK-3 holds when requests arrive at the same time: of any set of simultaneous requests, no two overlapping ones both succeed. The database enforces this ([ADR 0002](adr/0002-overlap-enforced-by-exclusion-constraint.md)).                                                                                                                                                                   |
| BOOK-5 | Booking an unknown room answers 404 `room_not_found` and stores nothing.                                                                                                                                                                                                                                                                                                                        |
| BOOK-6 | `GET /rooms/:roomId/bookings` answers 200 with `{ bookings }`, that room's bookings ordered by `startsAt`; 404 `room_not_found` for an unknown room.                                                                                                                                                                                                                                            |
| BOOK-7 | `DELETE /bookings/:bookingId` cancels a booking: 204, the booking is gone and its interval is free. 404 `booking_not_found` if there is no such booking.                                                                                                                                                                                                                                        |
| BOOK-8 | A deadlock or serialization failure in the database is retried, up to 3 attempts in total. If it persists the answer is 503 `try_again` with `Retry-After: 1`. It never surfaces as a 500.                                                                                                                                                                                                      |

## API conventions

| ID    | Rule                                                                                                                                                                                |
| ----- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| API-1 | Every error answers `{ "error": { "code", "message" } }`. Input that fails validation (body, path parameter, malformed JSON) answers 400; an unknown route answers 404 `not_found`. |
| API-2 | An unexpected failure answers 500 `internal_error` with no detail of the cause; the cause is logged with its stack.                                                                 |
| API-3 | `GET /healthz` answers 200 `{ "status": "ok" }` when the database answers a query, and 503 `{ "status": "unavailable" }` when it does not.                                          |

## Configuration

| ID     | Rule                                                                                                                                 |
| ------ | ------------------------------------------------------------------------------------------------------------------------------------ |
| CONF-1 | The service does not start without a `DATABASE_URL` that is a `postgres://` URL. There is no default, and an empty value is refused. |
| CONF-2 | A configuration error names the variable and the reason, never the value.                                                            |
| CONF-3 | `PORT` (default 3000, 1 to 65535), `HOST` (default `0.0.0.0`) and `LOG_LEVEL` (default `info`) are optional.                         |

## Not specified yet

Authentication and authorisation (anyone who can reach the API can book and cancel; `bookedBy` is free text), changing or deleting a room, changing a booking, filtering or paginating lists, recurring bookings. Each needs rules here before code.
