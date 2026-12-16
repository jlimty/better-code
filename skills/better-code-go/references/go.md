# Go details for better-code-go

## Rules for AGENTS.md

Lint cannot check these. Copy the ones that fit the project into its AGENTS.md: a rule about HTTP handlers, a database or concurrent writers does not belong in a command-line tool that has none.

1. **Encode the response before writing the status.** Once `WriteHeader` has run, an encoding failure can only produce a truncated body with a success status. Marshal first; on failure answer 500.

   ```go
   func writeJSON(w http.ResponseWriter, log *slog.Logger, status int, v any) {
   	body, err := json.Marshal(v)
   	if err != nil {
   		log.Error("encode response", "error", err)
   		w.Header().Set("Content-Type", "application/json")
   		w.WriteHeader(http.StatusInternalServerError)
   		body = []byte(`{"error":"internal error"}`)
   	} else {
   		w.Header().Set("Content-Type", "application/json")
   		w.WriteHeader(status)
   	}
   	if _, err := w.Write(append(body, '\n')); err != nil {
   		log.Info("write response", "error", err) // the client went away
   	}
   }
   ```

2. **Shutdown keeps the caller's context values and force-closes on timeout.** Derive the shutdown context with `context.WithoutCancel(ctx)` (the signal context is already cancelled), and call `srv.Close()` when `Shutdown` times out, or a stuck request holds the process and its database connection past the limit.

   ```go
   shutdownCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), shutdownTimeout)
   defer cancel()
   if err := srv.Shutdown(shutdownCtx); err != nil {
   	return errors.Join(fmt.Errorf("shutdown: %w", err), srv.Close())
   }
   ```

3. **An error you cannot return is logged, not discarded.** Where nothing can be returned (a write after headers are sent, a deferred `Close` on a read-only file), log it at a fitting level. `_ = f()` and an unchecked `defer f.Close()` on a writer both lose information.

   ```go
   defer func() {
   	if err := f.Close(); err != nil {
   		log.Warn("close input", "path", path, "error", err)
   	}
   }()
   ```

   For a file you wrote, return the `Close` error instead, joined with any earlier error: a failed `Close` can mean the data never reached disk.

4. **Project invariants become `forbidigo` rules.** When AGENTS.md states a "never use X" invariant (for example `time.Local` in a service that bills in one fixed zone), add a `forbidigo` pattern so lint enforces it, and show it failing once.

5. **Time-dependent tests run under more than one TZ.** If business rules depend on a zone, add a `test-tz` target that runs those packages under `TZ=UTC` and `TZ=America/New_York` with `-count=1` (the test cache ignores `TZ`). Load zones with `time.LoadLocation` and import `time/tzdata` so the host's zone database does not matter.

6. **A test of graceful shutdown closes its client's idle connections first.** `http.Transport` sometimes dials a spare connection that never carries a request, and `srv.Shutdown` waits 5 seconds before closing such a connection. A test that cancels and then waits 5 seconds or less for the server to return is flaky: it fails on some runs, more often under `-race` and on CI.

   ```go
   client.CloseIdleConnections() // before cancel, or Shutdown can wait 5 s
   cancel()
   select {
   case err := <-done: // ...
   case <-time.After(5 * time.Second):
   	t.Fatal("run did not return after cancel")
   }
   ```

7. **Database concurrency:** if the project writes to a database concurrently, copy the concurrency rule from [database.md](database.md#database-concurrency-rule-for-agentsmd).

8. **HTTP tests:** if the project serves HTTP requests, copy the HTTP test rule from [http-server.md](http-server.md#rule-for-agentsmd).

## Lint additions

Merge into whatever `.golangci.yml` the project has (golangci-lint v2 syntax):

```yaml
linters:
  enable:
    - bodyclose
    - contextcheck   # catches a shutdown context built from context.Background()
    - errorlint      # errors.Is/As instead of ==; %w use
    - nilerr
    - noctx
    - nolintlint
  settings:
    errcheck:
      check-blank: true          # `_ = f()` does not silence an error
      check-type-assertions: true
    nolintlint:
      require-explanation: true
      require-specific: true
  exclusions:
    rules:
      - path: _test\.go
        linters: [noctx]         # tests may call httptest.NewRequest, net.Listen
```

Show `check-blank` failing once (`_ = os.Remove("x")`); it is off by default.

## Tool pinning

Every tool is built from source through the module proxy and checked against a go.sum. Each tool gets its own module under `tools/`, so its dependencies stay out of the service's module graph. That holds for govulncheck too, small as it is: in the root module its requirements set a floor under the service's own `golang.org/x/...` versions, and downgrading one of those downgrades the scanner with it, to a release that may no longer build. `vuln` would then fail on a compile error and never show the advisory.

```sh
# One module per tool under tools/ (run from the repo root)
root=$(go list -m)
mkdir -p tools/govulncheck tools/golangci-lint tools/gitleaks tools/gremlins
(cd tools/govulncheck && go mod init "$root/tools/govulncheck" && go get -tool golang.org/x/vuln/cmd/govulncheck@latest)
(cd tools/golangci-lint && go mod init "$root/tools/golangci-lint" && go get -tool github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest)
(cd tools/gitleaks && go mod init "$root/tools/gitleaks" && go get -tool github.com/zricethezav/gitleaks/v8@latest)
(cd tools/gremlins && go mod init "$root/tools/gremlins" && go get -tool github.com/go-gremlins/gremlins/cmd/gremlins@latest)
go tool -modfile=tools/gitleaks/go.mod gitleaks version   # proves it builds
go tool -modfile=tools/govulncheck/go.mod govulncheck ./...   # scans the root module, whose go.mod it leaves alone
```

A tool module is complete when its go.mod has the `tool` line and a `require` for it and its go.sum holds every checksum the build needs: commit both. Prove each one with `go tool -modfile=tools/<name>/go.mod <tool> version` (or `--help`) without `-mod=mod`, so a missing checksum fails instead of being added; fix a gap with `go mod tidy` in the module, never a hand edit of go.sum. Where the module proxy cannot be reached, create the module with what the local module cache holds (`GOFLAGS=-mod=mod GOPROXY=off go get -tool …`); if that fails, leave the module out rather than commit a partial go.mod, and list the gate as `not run` with the command that would create it.

The Makefile runs every tool through `go tool` (for example `go tool -modfile=tools/golangci-lint/go.mod golangci-lint run ./...`), never a binary on PATH: a copy already installed on your machine makes `make check` pass there and fail on a clean checkout. For the same reason the CI lint job runs `make lint` rather than golangci-lint's own action, so CI and the Makefile use one pinned version.

## Makefile targets

```make
COVERAGE_MIN ?= 80
CRITICAL ?= internal/<critical package>:95   # path:percent pairs, each above COVERAGE_MIN; the gate fails when empty
export COVERAGE_MIN CRITICAL
GO_TEST_TAGS ?=        # e.g. -tags=integration, if any test file has a build tag

# Every gate runs even when an earlier one fails, so a lint finding cannot hide
# a vulnerability; check fails when any gate failed, and names them.
CHECK_GATES := fmt lint test vuln secrets rules
.PHONY: check fmt lint test vuln secrets rules mutation $(CHECK_GATES)
check:
	@tmp=$$(mktemp -d "$${TMPDIR:-/tmp}/check.XXXXXX") || exit 1; \
	trap 'rm -rf "$$tmp"' EXIT; \
	trap 'exit 130' HUP INT TERM; \
	failed=; skipped=; \
	for gate in $(CHECK_GATES); do \
		: > "$$tmp/not-run"; \
		if ! CHECK_NOT_RUN="$$tmp/not-run" $(MAKE) --no-print-directory $$gate; then \
			failed="$$failed $$gate"; \
		elif [ -s "$$tmp/not-run" ]; then \
			skipped="$$skipped $$gate"; \
		fi; \
	done; \
	[ -z "$$skipped" ] || echo "check: not run:$$skipped" >&2; \
	if [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi

# Default (symbol-level) scan: it reports only vulnerabilities the code reaches.
GOVULNCHECK := go tool -modfile=tools/govulncheck/go.mod govulncheck
vuln:
	$(GOVULNCHECK) ./...

# Old profiles go first. Every run below writes its own profile, an empty one
# when its package fails to build, so the gate never reads the last good run's
# numbers. The Nth CRITICAL entry writes coverage-critical-N.out.
# The critical runs and the gate go on after a failing test, so one failure
# does not hide the critical bars; the target still fails.
test:
	rm -f coverage.out coverage-critical-*.out
	@status=0; \
	go test -race $(GO_TEST_TAGS) -covermode=atomic -coverpkg=./internal/... -coverprofile=coverage.out ./... || status=1; \
	i=0; for entry in $(CRITICAL); do \
		i=$$((i + 1)); pkg=$${entry%%:*}; \
		go test -race $(GO_TEST_TAGS) -covermode=atomic -coverprofile="coverage-critical-$$i.out" "./$$pkg" || status=1; \
	done; \
	sh scripts/coverage-gate.sh || status=1; \
	exit $$status

# Every spec rule needs a test whose own name carries its ID. The listing is
# captured first, so its exit status is kept (a pipe would lose it). The helper
# keeps the test names and drops tests whose first statement is t.Skip. The
# listing, the helper and `make test` all use -race and GO_TEST_TAGS, so a
# test that covers a rule is one the blocking suite runs.
rules:
	@out=$$(go test -race -list '.*' $(GO_TEST_TAGS) ./...) || { printf '%s\n' "$$out" >&2; echo "rules: go test -list failed" >&2; exit 1; }; \
	names=$$(printf '%s\n' "$$out" | go run scripts/skipped-tests.go -race $(GO_TEST_TAGS)) || { echo "rules: skipped-tests failed" >&2; exit 1; }; \
	printf '%s\n' "$$names" | sh scripts/rule-coverage.sh docs/spec.md

GITLEAKS := go tool -modfile=tools/gitleaks/go.mod gitleaks
secrets:
	$(GITLEAKS) git --redact -v
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml

# Report only, not part of check. gremlins exits 0 when it finds nothing to
# mutate (0.8.0 prints "No mutants in scope: nothing was tested."), so each
# run must show a "Test efficacy" line. The loop runs one directory at a time
# so that the line is checked for each; gremlins 0.7.0 and later also accept
# ./... . It times each mutant at its first coverage run times the
# coefficient. On gremlins 0.6.0 the default made every mutant of a fast
# suite "time out"; 50 is harmless on later versions. gremlins 0.7.0 and
# later need Go 1.27 to build: on an older Go, list mutation as not available.
GREMLINS := go tool -modfile=tools/gremlins/go.mod gremlins
MUTATION_DIRS ?= internal/<critical package with logic>
mutation:
	@[ -n "$(strip $(MUTATION_DIRS))" ] || { echo "mutation: MUTATION_DIRS is empty; a failure, not a score" >&2; exit 1; }
	@for dir in $(MUTATION_DIRS); do \
		echo "== $$dir"; \
		out=$$($(GREMLINS) unleash --timeout-coefficient 50 "./$$dir" 2>&1) || { echo "$$out"; exit 1; }; \
		echo "$$out"; \
		echo "$$out" | grep -q 'Test efficacy' || { echo "mutation: no mutants tested in $$dir; a failure, not a score" >&2; exit 1; }; \
	done
```

Why each detail is there:

- `check` runs each gate through `$(MAKE)` and fails at the end, instead of listing gates as prerequisites, where make stops at the first failure. Declare every Make target `.PHONY`, or a directory with the same name (such as `test/`) makes make report the target up to date and exit 0 without running it. A dependency change can fail lint (an upgrade or downgrade leaves a `//nolint` directive unused, which `nolintlint` reports) and must still show what `govulncheck` finds. It exports `CHECK_NOT_RUN` to each gate; a gate counts as `not run` only when it exits 0 after writing a line to that file, as `scripts/needs-env.sh` does ([database.md](database.md)). Keep `govulncheck`'s default text output and scan mode: `-scan module` or `-scan package` reports vulnerabilities the code never calls.
- Every gate checks its tool's exit status. `fmt` runs `out=$(gofmt -l .) || exit 1`, then tests the output. `out=$(gofmt -l .)` alone passes when the tool is missing or crashes.
- `CRITICAL` bars sit above `COVERAGE_MIN` (95 against 80); without `COVERAGE_BASELINE` the gate fails a critical bar at or under the total (under it when the total is 100, so that bar must be 100 too). An adopted repository, once its baseline is set, may start a critical package lower, at its measured figure ([adoption.md](adoption.md#go-specifics)); until then that check fails, but `make test` has already written `coverage.out` for the first `--write-baseline`.

- `-coverpkg=./internal/...` counts the code under `internal/`. Where packages sit at the module root or under `pkg/`, use `./...` so the total covers them.
- `go test -list '.*'` prints every top-level test name in every package, and `ok <pkg> <time>` lines. `scripts/skipped-tests.go` (`templates/skipped-tests.go`) keeps the lines that start with `Test`, `Fuzz` or `Example`, and drops a `Test` or `Fuzz` function whose first statement is `t.Skip(…)`, `t.Skipf(…)` or `t.SkipNow()`, so a skipped test covers no rule. A `t.Skip` under a condition (`if os.Getenv("DATABASE_URL") == "" { t.Skip(…) }`) or after other statements still counts: the reviewer checks those. It reads the test files of each listed package that the build selects (GOOS, GOARCH, the `race` tag that `-race` sets, and the tags in `GO_TEST_TAGS`; it takes both as arguments), and drops a name only when every selected definition of it skips. It runs from the module root with `go run`; its `//go:build ignore` line keeps it out of `./...`, `go vet` and golangci-lint. If it fails, so does the gate, with `rules: skipped-tests failed`.
- The listing runs first and its status is checked. A test file that does not compile then fails the gate with `rules: go test -list failed`, instead of a pipe hiding the error and the gate reporting missing tests. Only stdout is captured: compiler errors and warnings go to stderr, straight to the terminal, so none of them is read as a test name.
- `go test -list` runs each package's `init` and `TestMain`. A `TestMain` that connects to a database fails the CI `rules` job, which has none, as `go test -list failed`. Skip the setup when listing: call `flag.Parse()` first, and if `flag.Lookup("test.list").Value.String() != ""`, call `m.Run()` and return at once (it only lists the tests).
- Pass the build tags your tests use in `GO_TEST_TAGS`, or a rule tested only behind a tag (an integration test) shows as uncovered. `make test` uses the same variable, so a tagged test that covers a rule also runs in the blocking suite. Use the same tags in the CI `rules` and `test` jobs.
- `CRITICAL` names at least one package. `scripts/coverage-gate.sh` fails when it is empty or not exported, so the critical bar cannot switch itself off. A module with one package at its root uses `CRITICAL ?= .:95`.
- Each `CRITICAL` entry gets a numbered profile, `coverage-critical-1.out`, `coverage-critical-2.out`, written by `make test` and read by the gate in the same order. A name built from the path would give `internal/a/b` and `internal/a-b` the same file, and the package tested last would score for both. `make test` deletes every profile before it runs, and every critical run writes its own profile even when its package fails, so the gate never reads old numbers.
- Go test names start with `Test`, so the ID follows an underscore: `TestCreate_BOOK3_RejectsOverlap`. `TestBOOK3Overlap` does not count, because the `T` before `BOOK` is a letter, so the ID does not start a word.
- Only top-level test functions are listed. A subtest name (`t.Run("BOOK-3", ...)`) does not count, and neither does a comment or the file name.

`.gitignore` gets `coverage*.out` and `bin/`; keep the gitleaks worktree allowlist in step.

## Mutation testing

Run it as a report on the critical packages that hold logic. A package with nothing to mutate (a store that only locks and copies) stays off `MUTATION_DIRS` with the reason in a comment; its rules are mutated where the logic lives (for example an `Overlaps` method in the domain package). A "lived" mutant means a change to the code left every test green: either add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline. Report a run with zero tested mutants as a failure, never as a score.
