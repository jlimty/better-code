# Specification

The behaviour rules of the service. Each rule has an ID; tests name the rule they
check (`test_book3_rejects_overlap`). Change a rule here first, then the tests,
then the code. A rule with no test, or code with no rule, is a finding.

All request and response bodies are JSON. Unknown fields in a request body are
rejected with 422. Errors have the form `{"detail": ...}`.

## Rooms

| ID | Rule |
|---|---|
| ROOM-1 | `POST /rooms` creates a room from `name` (1 to 100 characters after trimming surrounding whitespace) and `capacity` (integer, 1 to 10000) and returns 201 with `id`, `name`, `capacity`. Anything else is 422. |
| ROOM-2 | Room names are unique (exact match after trimming). A duplicate is 409, including when two creates arrive at the same time: exactly one succeeds. |
| ROOM-3 | `GET /rooms` lists all rooms ordered by name. `GET /rooms/{id}` returns one room, or 404. |

## Bookings

| ID | Rule |
|---|---|
| BOOK-1 | `POST /rooms/{room_id}/bookings` creates a booking from `title` (1 to 200 characters after trimming), `starts_at` and `ends_at`, and returns 201 with `id`, `room_id`, `title`, `starts_at`, `ends_at`. Times are instants: ISO 8601 with a UTC offset. A time without an offset is 422, never guessed. Responses give times in UTC. |
| BOOK-2 | `starts_at` must be before `ends_at`. An empty or backwards interval is 422. |
| BOOK-3 | Two bookings for the same room never overlap. A booking occupies the half-open interval `[starts_at, ends_at)`, so one booking may start at the instant another ends. A request that overlaps an existing booking is 409 and changes nothing. Bookings in different rooms are independent. |
| BOOK-4 | BOOK-3 holds when requests arrive at the same time. Of several simultaneous requests that overlap one another, the accepted ones never overlap; each of the others gets 409. No such request gets a 5xx. |
| BOOK-5 | A booking request or a booking list for an unknown room is 404. `GET /bookings/{id}` for an unknown booking is 404. |
| BOOK-6 | `GET /rooms/{room_id}/bookings` lists that room's bookings ordered by `starts_at`. |
| BOOK-7 | `DELETE /bookings/{id}` cancels a booking: 204, and the slot can be booked again. An unknown or already cancelled booking is 404. |

## Service

| ID | Rule |
|---|---|
| SVC-1 | `GET /healthz` returns 200 while the process runs and does not touch the database. `GET /readyz` returns 200 when the database answers and 503 when it does not. |

## Not in scope (yet)

These are deliberate gaps, not oversights. Adding one starts with a rule here.

- Authentication and authorisation: any caller can create and cancel any booking.
- Changing a booking (cancel and rebook instead), deleting or renaming a room.
- Paging and time filters on the list endpoints.
- Rules about "now" or calendar days (no bookings in the past, opening hours,
  maximum length). The service compares instants only, so it has no business
  time zone. The first such rule must name one (see AGENTS.md, Python rules).
