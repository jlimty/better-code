# HTTP tests and the `test-server` gate

Read this when the project serves HTTP requests (an API or web service).

## Rule for AGENTS.md

Copy this into the repository's `AGENTS.md` alongside the other rules from [go.md](go.md#rules-for-agentsmd):

- **New HTTP tests call the `http.Handler` in-process with `httptest.NewRecorder()`, without opening a port.** Build requests with `httptest.NewRequest` and pass them directly to the app's `http.Handler` (routes, middleware, decoding, error handling, response encoding) — never `httptest.NewServer` or `net.Listen` inside handler tests. This avoids binding a socket and nothing else: a missing database is no reason to put an in-memory store or mock behind the handler. Tests that need a real TCP listener (startup on an ephemeral port, answering a real request, graceful shutdown on context cancel or `SIGTERM`) go in `test-server`.

Leave out the last sentence when the project has no `test-server` gate, and add `"Tests that already open a port stay as they are."` if an existing repository has such tests.

## Entry file and `test-server`

Keeping HTTP tests in-process lets `make test` run where ports are blocked, as they are in many agent sandboxes. Build the `http.Handler` in `internal/` and keep `cmd/<app>/main.go` thin (config, wiring, listen, graceful shutdown).

A new project that starts a server has `test-server`: tests behind a `//go:build server` build tag that bind a free port (`127.0.0.1:0`), check one real request/response, and prove graceful shutdown (with `client.CloseIdleConnections()` before cancel; rule 6 in [go.md](go.md#rules-for-agentsmd)). Keeping them behind `//go:build server` ensures `make test` (`go test -race ./...`) never opens a port:

- Add a `test-server` target (`go test -race -tags=server ./...`), list `test-server` in `CHECK_GATES`, and guard it with `scripts/needs-env.sh` ([database.md](database.md)) if starting the server or answering that request needs a database or another service. Keep domain rule tests in in-process tests (or pass `-tags=server` in `GO_TEST_TAGS` if a `server`-tagged test covers a spec rule).
- In CI, add a `test-server` job with every service and variable that starting the server needs, and list it with the required checks.
- Prove it where ports work: it passes, then the test itself fails when the server does not listen. Where ports are blocked it fails either way, which proves nothing.

In an existing repository, leave tests that already open a port (`httptest.NewServer`, `net.Listen`) as they are, write new HTTP tests with `httptest.NewRecorder()`, and add `test-server` only if the user asks for it.

In-process HTTP testing is how tests are written everywhere — not a way round a sandbox. Where the sandbox blocks ports, `test-server` fails and `make check` names it as failed, as does `make test` where an existing test opens a port. Leave the gate in `CHECK_GATES`, do not catch the error to skip it, and report it as `not run` with what was refused.
