.DEFAULT_GOAL := help
.PHONY: help install fmt lint typecheck test test-race audit secrets rules check mutation db-up db-down migrate run image deploy

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

install: ## Install the locked dependencies (fails if uv.lock is stale)
	uv sync --locked

fmt: ## Format and apply safe lint fixes
	uv run ruff format .
	uv run ruff check --fix .

lint: ## Formatting and lint
	uv run ruff format --check .
	uv run ruff check .

typecheck: ## mypy --strict over src, tests, scripts, migrations
	uv run mypy

# Selection arguments for the suite (e.g. -m "not slow"), shared by test and
# rules, so a test the suite deselects covers no rule.
PYTEST_SELECT ?=

test: ## Tests with the total floor, then each critical module from its own tests (needs PostgreSQL)
	uv run pytest $(PYTEST_SELECT)
	uv run python scripts/coverage_critical.py

test-race: ## The concurrency tests 20 times; one failure is a bug, not noise (needs PostgreSQL)
	@for i in $$(seq 20); do \
		uv run pytest -q --no-cov tests/test_concurrency.py || { echo "test-race: failed on run $$i" >&2; exit 1; }; \
	done

audit: ## pip-audit over the locked dependencies, hashes required
	@req=$$(mktemp) && trap 'rm -f "$$req"' EXIT && \
	uv export --frozen --format requirements-txt --no-emit-project --quiet > "$$req" && \
	uv run pip-audit --strict --require-hashes --disable-pip --progress-spinner off -r "$$req"

# gitleaks as a container pinned by digest. Run from the repository root on
# `.`, so the worktree allowlist sees relative paths. Needs Docker: without it
# the target fails, which is the point (a missing tool is not a pass).
GITLEAKS_IMAGE := $(shell sed -n 's/^FROM //p' tools/gitleaks/Dockerfile)
GITLEAKS = docker run --rm --user "$$(id -u):$$(id -g)" -v "$$PWD:/repo:ro" -w /repo $(GITLEAKS_IMAGE)
secrets: ## gitleaks over git history and the working tree (needs Docker)
	@[ -n "$(GITLEAKS_IMAGE)" ] || { echo "secrets: no FROM line in tools/gitleaks/Dockerfile" >&2; exit 1; }
	$(GITLEAKS) git --redact -v .
	$(GITLEAKS) dir --redact -v --config scripts/gitleaks-worktree.toml .

# Every gate runs even when an earlier one fails, so a lint finding cannot hide
# what audit reports; check fails when any gate failed, and names them.
CHECK_GATES := lint typecheck test test-race audit secrets rules
check: ## Every blocking gate
	@failed=; for gate in $(CHECK_GATES); do \
		$(MAKE) --no-print-directory $$gate || failed="$$failed $$gate"; \
	done; \
	if [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi

# Every spec rule needs a test whose own name carries its ID. scripts/rule_names.py
# lists the tests pytest selects (addopts, PYTEST_ADDOPTS and PYTEST_SELECT
# apply), without unconditionally skipped ones, into a temporary file; its
# status is checked before the names are read.
rules: ## Every rule in docs/spec.md has a test named after it, and no test names a missing rule
	@names=$$(mktemp "$${TMPDIR:-/tmp}/rules.XXXXXX") || exit 1; trap 'rm -f "$$names"' EXIT; \
	uv run python scripts/rule_names.py "$$names" $(PYTEST_SELECT) || { echo "rules: pytest listing failed" >&2; exit 1; }; \
	sh scripts/rule-coverage.sh docs/spec.md < "$$names"

# Report only, not part of check. mutmut exits 0 even when every mutant is
# "not checked", so the run must show at least one tested mutant.
mutation: ## Mutation testing over [tool.mutmut] source_paths (needs PostgreSQL)
	rm -rf mutants
	uv run mutmut run --max-children 1
	@res=$$(uv run mutmut results --all true) || exit 1; \
	echo "$$res" | awk -F': ' '{print $$2}' | sort | uniq -c; \
	tested=$$(echo "$$res" | grep -cE ': (killed|survived|timeout|suspicious)$$') || true; \
	[ "$$tested" -gt 0 ] || { echo "mutation: no mutant was tested; a failure, not a score" >&2; exit 1; }; \
	survived=$$(echo "$$res" | grep -E ': survived$$' || true); \
	[ -z "$$survived" ] || { echo "survived (add a test or log it as equivalent):"; echo "$$survived"; }

db-up: ## Start the local PostgreSQL from compose.yaml and wait until it is healthy
	docker compose up -d --wait db

db-down: ## Stop the local PostgreSQL and delete its data
	docker compose down -v

migrate: ## Apply migrations to DATABASE_URL
	uv run alembic upgrade head

run: ## Run the API with reload against DATABASE_URL
	uv run uvicorn --factory roombooking.main:create_app --reload

image: ## Build the service image
	docker build -t roombooking:dev .

# Stub: the real deploy is out of scope for this repository.
deploy: image ## Ship the image (stub)
	@echo "deploy: would ship roombooking:dev"
