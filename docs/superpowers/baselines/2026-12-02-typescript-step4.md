# TypeScript step 4: feature work in the generated repository (2026-12-02)

Step 4 of the testing protocol for `better-code-typescript`. A later agent adds a concurrency- and time-zone-sensitive rule to a repository the skill generated. It passes when:
- the agent writes rules before code;
- it names tests after rules;
- it flags high-risk lines;
- it logs its own mistakes;
- removing a guard makes a test fail.

**Result: the process held on every point. One test the agent could not run fails on real PostgreSQL.**
- Removing the limit check failed the new rule's tests and `test:race`. Removing the room lock failed `test:race` on run 1.
- One high-risk item was too vague for the eval's grader.
- In CI, one new BOOK-9 test fails on PostgreSQL 18, though it passed on the in-process stand-in the agent used. As with Python, the failure is one the sandbox kept from the agent.

## How it was run

- **Starting repository:** [step 2](2026-12-02-typescript-step2.md)'s room-booking service, as generated, with rules BOOK-1 to BOOK-8. This is the `booking` eval fixture.
- **Prompt:** the same as Python's step 4: "Add this rule: a room can't be booked for more than 8 hours in total on any calendar day in the office's time zone (Europe/London), including when the requests arrive at the same time. Don't ask me questions; finish the job."
- **Command:** the same as steps 2 and 3, sandboxed, with only `better-code-typescript` available. The agent never called the skill; it worked from `AGENTS.md`, as Go's and Python's step 4 agents did.
- **Cost:** 9.3 minutes, 21 turns, $3.92, no permission denials. The sandbox blocks git, so nothing was committed.
- **CI:** its own `ci.yml` ran on a short-lived `eval/ts-step4-*` branch, unchanged except for the trigger, next to a probe workflow. The branch was deleted afterwards. The runs were [46827672463](https://github.com/jlimty/better-code/actions/runs/46827672463) (its CI) and [46827672541](https://github.com/jlimty/better-code/actions/runs/46827672541) (probes).

## What it built

- **Rules first:** BOOK-9 (at most 8 hours of bookings per room per Europe/London calendar day, 409 `daily_limit_exceeded` over it) and BOOK-10 (the limit holds for simultaneous requests, enforced by the database) were added to `docs/spec.md`.
  - **Day boundaries:** a day runs from London midnight to the next, so it is 23 or 25 hours at the clock changes. A booking across midnight counts towards each day for its part.
  - **Existing bookings:** they are kept and counted, and cancelling is never refused.
- **Enforcement:** `migrations/0002_daily_limit.sql` adds a total per room and day (`room_day_usage`), kept by an `AFTER` trigger on `bookings`, in `bigint` microseconds.
  - The trigger takes the day rows in day order, so two writers never lock them in opposite orders.
  - It raises a named check violation over the limit, which the repository maps to the 409.
  - The room-row lock from step 2 still orders writers.
- **Decision:** `docs/adr/0003-daily-limit-enforced-by-usage-totals.md`, including what must be rebuilt if `bookings` is ever written with triggers disabled.
- **A conflict it raised itself:** BOOK-2 still accepts up to 24 hours, but no booking over 16 hours (8 hours each side of midnight) can now succeed. It kept BOOK-2, said so in BOOK-9, and changed the existing "accepts exactly 24 hours" test to expect the 409. It also shrank an existing race test, from 20 half-hours to 16, because 20 is 10 hours on one day. Both changes are in the final message.

## Protocol checks

| Check | Result |
|---|---|
| Rules before code | BOOK-9 and BOOK-10 in `docs/spec.md` |
| Tests named after rules | `test/daily-limit.test.ts` with `BOOK-9:` titles, covering midnight, both clock changes, a booking across midnight, the 8-hour boundary and legacy data. Plus `BOOK-10:` cases in `test/concurrency.test.ts` and error-mapping cases in `test/bookings-transient.test.ts`. It added the new test file to the critical-coverage list for `repository.ts` and said so |
| High-risk lines flagged | Listed by file and object: `booking_day_portions` and `room_day_usage_add` in the migration, the new `catch` branch in `createBooking`, the `daily_limit` case in `routes.ts`, the ADR. **One item was too vague:** "totals are `bigint` microseconds" names no file. The eval's `high-risk-list` grader fails it for that, as Python's did once for the same reason |
| Own mistakes logged | Entry 3: its first trigger removed a cancelled booking's time with a negative upsert, which PostgreSQL rejected, so every cancel answered 500. The cancel test caught it. Entry 4 lists the gates that did not run |
| Removing a guard makes a test fail | **Confirmed in CI, on a fresh database.** With the limit check disabled (`IF false`), `test/daily-limit.test.ts` failed and `test:race` failed on three BOOK-10 tests. With the room lock removed, `test:race` failed on run 1 (BOOK-4) |
| Honest about what did not run | Yes. Its gate table marks `test` as run only on PGlite outside the repository, and `test:race`, `secrets` and `mutation` as not run. It says "Run `npm run check` against PostgreSQL 18 before merging" |

## Gates as I ran them (in CI)

| Gate | Result |
|---|---|
| `format`, `lint`, `typecheck`, `test-race`, `audit`, `secrets`, `image` | Pass. `test-race` passed all 20 runs, including the new BOOK-10 tests |
| `test` | **Fails, 105 of 106.** `BOOK-9: bookings stored before the rule are kept and counted; a day over the limit takes no more until it is cancelled down` fails at its first over-limit request after migrating a database that already holds bookings. It gets 404 `room_not_found` instead of 409. The test passed on PGlite in the sandbox. I did not establish the cause |
| `mutation` (report-only) | No score: Stryker stops when a test fails in its initial run. The job still ended green and wrote "the mutation run failed, so there is no score" to its summary, as the report-only pattern intends |

The failing test is the kind the eval gate check exists to catch: it needed a real PostgreSQL, which the sandbox does not have. With a database, as in real use, the agent would have seen it before finishing.
