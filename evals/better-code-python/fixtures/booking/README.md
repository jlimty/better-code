# roombooking

A small REST API for booking meeting rooms. Two bookings for the same room never
overlap, including when requests arrive at the same time: PostgreSQL enforces
the rule with an exclusion constraint
([ADR 0001](docs/adr/0001-overlap-rule-enforced-by-postgresql.md)).

The code is written by AI coding agents and reviewed by a human. The rules for
agents are in [AGENTS.md](AGENTS.md); the behaviour rules are in
[docs/spec.md](docs/spec.md).

## API

| Method and path | Result |
|---|---|
| `POST /rooms` `{"name", "capacity"}` | 201; 409 if the name is taken |
| `GET /rooms`, `GET /rooms/{id}` | 200; 404 |
| `POST /rooms/{id}/bookings` `{"title", "starts_at", "ends_at"}` | 201; 409 if it overlaps; 404 unknown room; 422 invalid |
| `GET /rooms/{id}/bookings` | 200, ordered by start |
| `GET /bookings/{id}` | 200; 404 |
| `DELETE /bookings/{id}` | 204; 404 |
| `GET /healthz`, `GET /readyz` | liveness; readiness (503 without the database) |

Times are ISO 8601 with an offset (`2030-03-04T09:00:00Z`); a time without one
is rejected. A booking occupies `[starts_at, ends_at)`, so back-to-back bookings
are allowed. Interactive docs are at `/docs` when the service runs.

Not there yet, on purpose: authentication, editing a booking, paging. See "Not
in scope" in the spec. Do not expose this service to untrusted callers as is.

## Run it

Needs [uv](https://docs.astral.sh/uv/) 0.11.32, Docker, and make.

```sh
make install
make db-up                 # PostgreSQL 18 on 127.0.0.1:5432
export DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5432/roombooking
make migrate
make run                   # http://127.0.0.1:8000/docs
```

```sh
room=$(curl -s localhost:8000/rooms -H 'content-type: application/json' \
  -d '{"name": "Atlas", "capacity": 8}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
curl -s localhost:8000/rooms/$room/bookings -H 'content-type: application/json' \
  -d '{"title": "Planning", "starts_at": "2030-03-04T09:00:00Z", "ends_at": "2030-03-04T10:00:00Z"}'
```

Without Docker, point `DATABASE_URL` and `TEST_DATABASE_URL` at any PostgreSQL
13 or later with a UTF-8 database (the test database name must end in `_test`).

## Quality gates

`make check` runs every blocking gate; CI runs the same targets, one job each.

| Gate | What it checks |
|---|---|
| `lint` | `ruff format --check`, `ruff check` (including swallowed exceptions, blanket suppressions, naive datetimes) |
| `typecheck` | `mypy --strict` over source, tests, scripts and migrations |
| `test` | pytest against a real PostgreSQL; 90% total branch coverage; `booking.py` and `schemas.py` at 100% from their own tests only |
| `test-race` | the concurrency tests 20 times in a row |
| `audit` | `pip-audit` over the locked dependencies, hashes required |
| `secrets` | gitleaks (release pinned by SHA-256 in `tools/gitleaks/checksums.txt`) over git history and the working tree; needs no Docker |
| `rules` | every spec rule has a test whose own name carries its ID, and no test names an ID the spec lacks |
| `image` (CI only) | the Dockerfile builds and the container answers `/healthz` |
| `mutation` (report-only) | mutmut over the critical modules; the baseline is in the review log |

## CI/CD

`.github/workflows/ci.yml` runs on pull requests, on `main`, and weekly. After
every required check passes on a push to `main`, `publish` pushes the image to
`ghcr.io/<owner>/<repo>` tagged with the commit SHA and `latest`. Where the
image runs is not decided yet; run `alembic upgrade head` from the image as the
release step, then start it with `DATABASE_URL` set.

Dependabot (`.github/dependabot.yml`) proposes weekly updates for Python
packages, GitHub Actions, and the pinned images (Python, uv, PostgreSQL).

Repository settings to turn on once (they cannot live in the repo):

- Branch protection on `main`: require a pull request with one approving
  review, and the checks `lint`, `typecheck`, `test`, `test-race`, `audit`,
  `secrets`, `rules`, `image`.
- Environment `production`: required reviewers, if publishing should wait for a
  person.

## Review workflow

1. The agent changes the spec, tests and code in one branch and runs `make check`.
2. The pull request template makes it list the high-risk parts (time,
   concurrency, SQL, validation, gates, dependencies) for line-by-line reading.
3. The human reviews; any AI mistake found goes in
   [docs/ai-review-log.md](docs/ai-review-log.md) with a guardrail decision.
