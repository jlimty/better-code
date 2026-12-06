# AI review log

Every notable AI mistake, how it was caught, and what guardrail (if any) now prevents it. Prefer the strongest guardrail that fits: a lint rule, then a test, then an AGENTS.md rule. "None" needs a reason.

| # | Date | Task/Rule | What the AI got wrong | Caught by (review/test/lint/scan/mutation) | Fix | Guardrail decision |
|---|---|---|---|---|---|---|
| 1 | 2026-12-01 | BOOK-1 | The create response echoed `starts_at`/`ends_at` in the request's offset (`+09:00`) instead of UTC; only re-read rows came back normalised. | test (`test_book1_times_are_instants_returned_in_utc`, written from the rule before running the code) | `UtcDatetime` serialiser on `BookingRead` | Test: the one above. |
| 2 | 2026-12-01 | BOOK-4 | The first concurrency tests (12 threads) stayed green with the room row lock removed, so they did not prove what the code comment claimed. A stress run showed 116 deadlock errors in 4,800 requests without the lock. | review (deliberately removing the lock to see the tests fail) | Added `test_book4_contended_writers_queue_instead_of_deadlocking` (32 writers, 12 rounds); it failed 5 runs out of 5 without the lock. | Test, plus the AGENTS.md rule "Gates are proven" now names concurrency tests explicitly. |
| 3 | 2026-12-01 | setup | Tests used `httpx`, which Starlette's test client now deprecates in favour of `httpx2`; the warning is an error under `filterwarnings = error`. | test (collection failed) | Dev dependency switched to `httpx2`. | None needed: `filterwarnings = error` already catches the next one. |

## Mutation baseline

2026-12-01, `make mutation` over `booking.py` and `schemas.py`: 47 mutants, 42 killed, 5 survived. All five replace the id passed to a domain exception with `None` (`RoomNotFoundError(room_id)` to `RoomNotFoundError(None)`). The id is not part of any response, so no rule observes it: recorded as equivalent. If the id is ever logged or returned, add a test.

## Suppressions

None. (Each `# noqa: <code>`, `# type: ignore[<code>]`, `filterwarnings` ignore or `pragma: no cover` gets a row here with its reason.)
