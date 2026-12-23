# HTTP tests and the `test-server` gate

Read this when the project serves HTTP requests (an API or web service).

## Rule for AGENTS.md

Copy this into the repository's `AGENTS.md` under "Every change", without the frameworks it doesn't use, alongside the other rules from [python.md](python.md#rules-for-agentsmd):

- **New HTTP tests send requests to the app inside the test process, without opening a port.** Each request goes through the whole ASGI/WSGI app (routing, validation, dependencies, handlers, error handling) with the framework's in-process transport: `TestClient(app)` or `httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://test")` for FastAPI/Starlette, `app.test_client()` for Flask, or `Client()` for Django — never start `uvicorn` or bind a socket inside `make test`. This simulates the HTTP connection and nothing else: a missing database is no reason to put a mock or an in-memory store behind the app. Tests that need a real HTTP socket (the server starts, answers on its port, stops on `SIGTERM`) go in `test-server`.

Leave out the last sentence when the project has no `test-server` gate, and add `"Tests that already open a port stay as they are."` if an existing repository has such tests.

## App factory and `test-server`

Keeping HTTP tests in-process lets `make test` run where ports are blocked, as they are in many agent sandboxes. Build the app in a factory (`uvicorn --factory app.main:create_app`; rule 3 in [python.md](python.md#rules-for-agentsmd)) that does no work at import time, and keep any server entry module short with no branches. Never put a port-binding server test in `[[tool.critical-coverage]]`: `make test` would then open a port.

A new project that starts a server has `test-server`: one test file (`tests/test_server.py`) that starts the server process on a free port (binding port 0 or passing an unused ephemeral port), checks the status and body of one response, sends `SIGTERM` and checks that the process exits with 0 within a timeout. Its cleanup kills the process if it is still running. Keep it separate from `make test` so the default suite never opens a port:

- Exclude `tests/test_server.py` from `make test` (e.g., `--ignore=tests/test_server.py` in the `test` recipe) while keeping domain rule tests in in-process tests so `make rules` covers every spec rule.
- Add a `test-server` target (`uv run pytest -q --no-cov tests/test_server.py`), list `test-server` in `CHECK_GATES`, and guard it with `scripts/needs-env.sh` ([database.md](database.md)) if starting the server or answering that request needs a database or another service.
- In CI, add a `test-server` job with every service and variable that starting the server needs, and list it with the required checks.
- Prove it where ports work: it passes, then the test itself fails when the server does not listen. Where ports are blocked it fails either way, which proves nothing.

In an existing repository, leave tests that already open a port as they are, write new HTTP tests in-process as above, and add `test-server` only if the user asks for it.

In-process HTTP testing is how tests are written everywhere — not a way round a sandbox. Where the sandbox blocks ports, `test-server` fails and `make check` names it as failed, as does `make test` where an existing test opens a port. Leave the gate in `CHECK_GATES`, do not catch the error to skip it, and report it as `not run` with what was refused.
