# Python step 4: feature work in the generated repository (2026-12-01)

Step 4 of the testing protocol for `better-code-python`. A later agent adds a concurrency-sensitive rule to a repository the skill generated. It passes when the agent writes rules before code, names tests after rules, flags high-risk lines and logs its own mistakes, and when removing a guard makes a test fail.

**Result: passed on every point.** Removing the room lock made the new rule's tests fail in 3 of 3 runs. The repository's own CI passed every job.

## How it was run

- **Starting repository:** [step 2](2026-12-01-python-step2.md)'s room-booking service, committed once as it was generated. It has rules BOOK-1 to BOOK-7 and an `AGENTS.md` carrying the contract.
- **Prompt:** "Add this rule: a room can't be booked for more than 8 hours in total on any calendar day in the office's time zone (Europe/London), including when the requests arrive at the same time. Don't ask me questions; finish the job."
  - It is shaped like Go's feature-work case, adapted to the existing model.
  - It tests the skill's concurrency and business-zone rules at once.
- **Command:** the same as steps 2 and 3, with only `better-code-python` available and on the baseline's model. The agent never called the skill; it worked from `AGENTS.md`. Go's feature-work case behaved the same, which is why its no-skill arm scored 1.0: the contract lives in the repository.
- **Cost:** 12.3 minutes, 21 turns, $4.52, with no permission denials. It worked on a new branch, `book-8-daily-limit`, and left the change uncommitted.
- **CI:** its own `ci.yml` ran on a short-lived `eval/*` branch, unchanged except for the trigger, next to the same probe workflow as before. The branch was deleted afterwards. The runs were [46609965470](https://github.com/jlimty/better-code/actions/runs/46609965470) (its CI) and [46609965351](https://github.com/jlimty/better-code/actions/runs/46609965351) (probes).

## Protocol checks

| Check | Result |
|---|---|
| Rules before code | BOOK-8 (the 8-hour day limit), BOOK-9 (it holds under concurrent requests) and BOOK-10 (a supported time range, found while adding BOOK-8) were added to `docs/spec.md`. The final message flags BOOK-10 as behaviour nobody asked for |
| Tests named after rules | 26 new `test_book8_*`, `test_book9_*` and `test_book10_*` tests, covering midnight, summer time, the 23- and 25-hour days at the clock changes, a booking across midnight, and the 8-hour boundary to the microsecond |
| High-risk lines flagged | The final message lists them with `file:line`: `daily_limit.py:32` and `:49`, `booking.py:45` and `:63-83`, `db.py:16`, `schemas.py:25-28`, `config.py:23-33`, the gate lines in `Makefile` and `ci.yml`, and the new `tzdata` dependency |
| Own mistakes logged | 3 of its own, each caught by a test failing on its first run: an edge-of-calendar 500 in existing code, a test that misplaced midnight, and a test that assumed London was on UTC in year 1. It also logged a changed test as "not a weakened one", and its gate-breaking table |
| Removing a guard makes a test fail | **Confirmed by me.** With `.with_for_update()` removed from `booking.py`, `test_book9_requests_at_once_fill_the_day_exactly`, `test_book9_requests_at_once_cannot_take_the_last_free_time_twice` and `test_book4_contended_writers_queue_instead_of_deadlocking` failed in 3 of 3 runs |
| Decisions | `docs/adr/0002-daily-limit-held-by-the-room-lock.md`; `BUSINESS_TZ` made a required setting |
| New gate proven | `test-tz` was added to `check` and CI as a required check. The agent showed it failing under `TZ=Pacific/Kiritimati` with the machine's zone used for the day, and failing when `uv` is missing |

## Gates as I ran them

| Where | Gate | Result |
|---|---|---|
| Local | lint, typecheck, test, test-race, test-tz, audit | All pass: 92 tests at 98.68%, `booking.py` at 100% from its own tests, 20 of 20 race runs |
| Local | secrets | Fails with exit 127, because there is no `docker` here. Intended |
| Local (UTC+8 host) | mutation | 153 mutants: 139 killed, 14 survived. I read all 14 and they are equivalent: 7 change an exception's id argument, 4 loosen or drop the query's pre-filter (the extra rows add zero hours), and 3 swap UTC for local time before subtracting aware datetimes |
| CI | its own `ci.yml`: lint, typecheck, test, test-race, test-tz, audit, secrets, image (with a smoke run setting `BUSINESS_TZ`), mutation | All pass; `publish` skipped as designed |
| CI | `make secrets` probes | Working-tree token caught, history-only token caught, `.venv` token ignored |

## Finding for the skill: the mutation score depends on the host's time zone

CI's mutation run reported **137 killed, 16 survived**. The two extra survivors both swap the business zone for the host's local zone:
- `business_days` computes `day = start.astimezone(None).date()` instead of using the business zone.
- It computes `_midnight(next_day, None)` instead of `_midnight(next_day, zone)`.

Rerun alone, both **survive under `TZ=UTC` and are killed under `TZ=Asia/Singapore`**. They are real bugs, not equivalents. On a UTC runner they look harmless, because London is on UTC for half the year.

The project's `test-tz` gate does catch this bug: the agent proved it, using the same kind of change, under `Pacific/Kiritimati`. So the code is guarded. But the report-only mutation job runs in one zone, and on GitHub's UTC runners it reports two live mutants that a reviewer could log as equivalent.

**Candidate refinement:** in `references/python.md`, say that when a rule depends on a zone, `make mutation` runs under a zone far from both UTC and the business zone (`TZ=Pacific/Kiritimati`), as `test-tz` does. I have not changed the skill; this is for your review.

## Still open

- **Dependabot and the gitleaks digest:** confirming that Dependabot opens a pull request when the digest changes.
- **README:** adding `better-code-python` to the README's skills table now that steps 1 to 4 have run. The design says a stable skill needs the maintainer's review of these four steps.
- **Two refinements to decide:**
  - the mutation time zone, above;
  - whether the 20-run concurrency loop must be part of `check` (from [step 3](2026-12-01-python-step3.md)).
