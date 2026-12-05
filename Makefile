# Repo gates: the sync, eval-script, rule-coverage, skipped-tests and disabled-tests tests, then drift between shared/ and the skills.
#   make check      repo gates (CI runs this)
#   make eval       regression evals, no baseline arm (manual; uses your Claude login;
#                   EVAL_SKILL=skills/better-code-python or skills/better-code-typescript
#                   for that skill's cases)
#   make eval-full  the same with the no-skill baseline arm, for new or changed graders
#   make eval-gates make check on each with-skill project, in GitHub Actions (pushes a
#                   short-lived eval/* branch; RESULT=<path> picks another eval result)
.PHONY: check sync eval eval-full eval-gates

check:
	sh scripts/test-sync-shared.sh
	sh scripts/test-eval-scripts.sh
	sh scripts/test-rule-coverage.sh
	sh scripts/test-skipped-tests.sh
	sh scripts/test-disabled-tests.sh
	sh scripts/sync-shared.sh --check

sync:
	sh scripts/sync-shared.sh

EVAL_SKILL  ?= skills/better-code-go
EVAL_RUNS   ?= 1
EVAL_CASE   ?= *
EVAL_RESULT ?= $(EVAL_SKILL)/evals/results/latest.json
# No network grant for the Go proxy: tried, but Go's TLS check fails inside the
# sandbox and module zips redirect to storage.googleapis.com. Dependencies the
# agent could not fetch are filled in by the CI gate check (scripts/eval-deps.sh).
EVAL_FLAGS = --scaffold \
	--allow-tools Bash Write Edit \
	--keep-temp --no-publish --trust-plugin \
	--runs $(EVAL_RUNS) -j 3 --max-cost-usd 30 \
	--case '$(EVAL_CASE)' --json $(EVAL_RESULT)

eval:
	mkdir -p $(dir $(EVAL_RESULT))
	claude plugin eval $(EVAL_SKILL) --ablation none $(EVAL_FLAGS)

eval-full:
	mkdir -p $(dir $(EVAL_RESULT))
	claude plugin eval $(EVAL_SKILL) --ablation with-without $(EVAL_FLAGS)

eval-gates:
	sh scripts/eval-gates.sh $(or $(RESULT),$(EVAL_RESULT))
