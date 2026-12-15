# Every gate CI runs is a target here.
#   make check     blocking gates: fmt, lint, test (with coverage gate), vuln, secrets, rules
#   make mutation  report only, not part of check
#   make deploy    run by CI after every required check passes on main
SHELL := /bin/sh

GOLANGCI_LINT := go tool -modfile=tools/golangci-lint/go.mod golangci-lint
GOVULNCHECK   := go tool -modfile=tools/govulncheck/go.mod govulncheck
GITLEAKS      := go tool -modfile=tools/gitleaks/go.mod gitleaks
GREMLINS      := go tool -modfile=tools/gremlins/go.mod gremlins

COVERAGE_MIN ?= 80
# internal/booking holds the BOOK-* rules.
CRITICAL ?= internal/booking:95
export COVERAGE_MIN CRITICAL

.PHONY: check fmt lint test vuln secrets rules mutation deploy build

# Every gate runs even when an earlier one fails, so a lint finding cannot hide
# a vulnerability; check fails when any gate failed, and names them.
CHECK_GATES := fmt lint test vuln secrets rules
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

build:
	go build -o bin/booking ./cmd/booking

# Fails when gofmt itself fails, not only when it lists files.
fmt:
	@out=$$(gofmt -l .) || exit 1; \
	if [ -n "$$out" ]; then echo "gofmt needed:"; echo "$$out"; exit 1; fi

lint:
	$(GOLANGCI_LINT) run ./...

# Old profiles go first, so a failed run cannot leave the last good run's
# numbers for the gate. The Nth CRITICAL entry writes coverage-critical-N.out.
test:
	rm -f coverage.out coverage-critical-*.out
	@status=0; \
	go test -race -covermode=atomic -coverpkg=./internal/... -coverprofile=coverage.out ./... || status=1; \
	i=0; for entry in $(CRITICAL); do \
		i=$$((i + 1)); pkg=$${entry%%:*}; \
		go test -race -covermode=atomic -coverprofile="coverage-critical-$$i.out" "./$$pkg" || status=1; \
	done; \
	sh scripts/coverage-gate.sh || status=1; \
	exit $$status

vuln:
	$(GOVULNCHECK) ./...

secrets:
	$(GITLEAKS) git --redact -v
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml

# Every spec rule needs a test whose own name carries its ID. The listing is
# captured first so its exit status is kept (a pipe would lose it). Set
# GO_TEST_TAGS=-tags=<tag> for tests behind a build tag. scripts/skipped-tests.go
# keeps the test names and drops tests whose first statement is t.Skip.
GO_TEST_TAGS ?=
rules:
	@out=$$(go test -list '.*' $(GO_TEST_TAGS) ./...) || { printf '%s\n' "$$out" >&2; echo "rules: go test -list failed" >&2; exit 1; }; \
	names=$$(printf '%s\n' "$$out" | go run scripts/skipped-tests.go) || { echo "rules: skipped-tests failed" >&2; exit 1; }; \
	printf '%s\n' "$$names" | sh scripts/rule-coverage.sh docs/spec.md

# Report only, not part of check. gremlins takes one directory at a time and
# prints "No results to report" with exit 0 when it finds nothing to mutate,
# so each run must show a "Test efficacy" line.
MUTATION_DIRS ?= internal/booking
mutation:
	@for dir in $(MUTATION_DIRS); do \
		echo "== $$dir"; \
		out=$$($(GREMLINS) unleash --timeout-coefficient 50 "./$$dir" 2>&1) || { echo "$$out"; exit 1; }; \
		echo "$$out"; \
		echo "$$out" | grep -q 'Test efficacy' || { echo "mutation: no mutants tested in $$dir; a failure, not a score" >&2; exit 1; }; \
	done

# Stub: the real deploy is out of scope for this repository.
deploy: build
	@echo "deploy: would ship bin/booking"
