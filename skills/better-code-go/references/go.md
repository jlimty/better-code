# Go details for better-code-go

## Rules for AGENTS.md

Lint cannot check these. Copy them into the project's AGENTS.md.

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

Every tool is built from source through the module proxy and checked against a go.sum. Small tools go in the root go.mod; tools with large dependency trees get their own module, so their dependencies stay out of the service's module graph.

```sh
# govulncheck: a tool directive in the root module
go get -tool golang.org/x/vuln/cmd/govulncheck@latest
go tool govulncheck ./...

# gitleaks and gremlins: their own modules under tools/ (run from the repo root)
root=$(go list -m)
mkdir -p tools/gitleaks tools/gremlins
(cd tools/gitleaks && go mod init "$root/tools/gitleaks" && go get -tool github.com/zricethezav/gitleaks/v8@latest)
(cd tools/gremlins && go mod init "$root/tools/gremlins" && go get -tool github.com/go-gremlins/gremlins/cmd/gremlins@latest)
go tool -modfile=tools/gitleaks/go.mod gitleaks version   # proves it builds
```

golangci-lint is pinned the same way (its own `tools/` module), or by exact version in both the Makefile and the CI action.

## Makefile targets

```make
COVERAGE_MIN ?= 80
CRITICAL ?=            # path:percent pairs, e.g. internal/billing:95
export COVERAGE_MIN CRITICAL

test:
	go test -race -covermode=atomic -coverpkg=./internal/... -coverprofile=coverage.out ./...
	@for entry in $(CRITICAL); do \
		pkg=$${entry%%:*}; name=$$(echo "$$pkg" | tr '/' '-'); \
		go test -race -covermode=atomic -coverprofile="coverage-$$name.out" "./$$pkg" || exit 1; \
	done
	sh scripts/coverage-gate.sh

# Every spec rule needs a test whose own name carries its ID. The listing is
# captured first, so its exit status is kept (a pipe would lose it). The helper
# keeps the test names and drops tests whose first statement is t.Skip.
GO_TEST_TAGS ?=        # e.g. -tags=integration, if any test file has a build tag
rules:
	@out=$$(go test -list '.*' $(GO_TEST_TAGS) ./...) || { printf '%s\n' "$$out" >&2; echo "rules: go test -list failed" >&2; exit 1; }; \
	names=$$(printf '%s\n' "$$out" | go run scripts/skipped-tests.go) || { echo "rules: skipped-tests failed" >&2; exit 1; }; \
	printf '%s\n' "$$names" | sh scripts/rule-coverage.sh docs/spec.md

GITLEAKS := go tool -modfile=tools/gitleaks/go.mod gitleaks
secrets:
	$(GITLEAKS) git --redact -v
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml

# Report only, not part of check. gremlins takes one directory at a time (not
# ./...), and prints "No results to report" with exit 0 when it finds nothing
# to mutate, so each run must show a "Test efficacy" line. It times each
# mutant at its first coverage run times the coefficient; a fast suite runs
# quicker than one compile, so the default makes every mutant "time out".
GREMLINS := go tool -modfile=tools/gremlins/go.mod gremlins
MUTATION_DIRS ?= internal/<critical package with logic>
mutation:
	@for dir in $(MUTATION_DIRS); do \
		echo "== $$dir"; \
		out=$$($(GREMLINS) unleash --timeout-coefficient 50 "./$$dir" 2>&1) || { echo "$$out"; exit 1; }; \
		echo "$$out"; \
		echo "$$out" | grep -q 'Test efficacy' || { echo "mutation: no mutants tested in $$dir; a failure, not a score" >&2; exit 1; }; \
	done
```

Add `rules` to the `check` target. Why each detail is there:

- `go test -list '.*'` prints every top-level test name in every package, and `ok <pkg> <time>` lines. `scripts/skipped-tests.go` (`templates/skipped-tests.go`) keeps the lines that start with `Test`, `Fuzz` or `Example`, and drops a `Test` or `Fuzz` function whose first statement is `t.Skip(…)`, `t.Skipf(…)` or `t.SkipNow()`, so a skipped test covers no rule. A `t.Skip` under a condition (`if os.Getenv("DATABASE_URL") == "" { t.Skip(…) }`) or after other statements still counts: the reviewer checks those. It reads the test files of each listed package, ignoring build tags, and drops a name only when every definition of it skips. It runs from the module root with `go run`; its `//go:build ignore` line keeps it out of `./...`, `go vet` and golangci-lint. If it fails, so does the gate, with `rules: skipped-tests failed`.
- The listing runs first and its status is checked. A test file that does not compile then fails the gate with `rules: go test -list failed`, instead of a pipe hiding the error and the gate reporting missing tests. Only stdout is captured: compiler errors and warnings go to stderr, straight to the terminal, so none of them is read as a test name.
- `go test -list` runs each package's `init` and `TestMain`. A `TestMain` that connects to a database fails the CI `rules` job, which has none, as `go test -list failed`. Skip the setup when listing: call `flag.Parse()` first, and if `flag.Lookup("test.list").Value.String() != ""`, call `m.Run()` and return at once (it only lists the tests).
- Pass the build tags your tests use in `GO_TEST_TAGS`, or a rule tested only behind a tag (an integration test) shows as uncovered. Use the same tags in the CI `rules` job.
- Go test names start with `Test`, so the ID follows an underscore: `TestCreate_BOOK3_RejectsOverlap`. `TestBOOK3Overlap` does not count, because the `T` before `BOOK` is a letter, so the ID does not start a word.
- Only top-level test functions are listed. A subtest name (`t.Run("BOOK-3", ...)`) does not count, and neither does a comment or the file name.

`.gitignore` gets `coverage*.out` and `bin/`; keep the gitleaks worktree allowlist in step.

## Mutation testing

Run it as a report on the critical packages that hold logic. A package with nothing to mutate (a store that only locks and copies) stays off `MUTATION_DIRS` with the reason in a comment; its rules are mutated where the logic lives (for example an `Overlaps` method in the domain package). A "lived" mutant means a change to the code left every test green: either add the test that kills it, or record it as equivalent (no behaviour change) in the AI review log. Record the first score in the log as a baseline. Report a run with zero tested mutants as a failure, never as a score.
