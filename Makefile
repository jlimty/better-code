# Repo gates: skill frontmatter and size, then the sync and eval-script tests, a test suite
# for every executable gate template (docs/contributing.md#gate-tests), the
# template inventory, then drift between shared/ and the skills.
#   make check      repo gates (CI runs this)
#   make sync       rewrite the generated blocks and shared template copies
#   make lint-templates  run the TypeScript lint templates (ESLint, oxlint) on the
#                   cases the lint gate must flag; installs the linters from
#                   npm, so it needs network access and is not part of check
#   make eval-agent AGENT=<name>  run a skill's eval cases with one agent through
#                   scripts/eval-agent.sh and its adapter scripts/agents/<name>.sh
#                   (claude, codex, copilot, dsh, agy, muse); manual, uses your login.
#                   EVAL_SKILL picks the skill (TypeScript by default, which has
#                   four cases; Go has one, existing-repo); EVAL_CASE names one
#                   case, and without it every case of the skill runs; EVAL_RUNS
#                   repeats each; EVAL_PROBE=1 also runs the handoff probe on a
#                   new project, which runs code the agent wrote. The adapter's
#                   env vars (CODEX_MODEL, CODEX_EFFORT, ...) pick the model.
#   make eval-muse, eval-agy  the same with AGENT=muse or AGENT=agy
# Eval cases live in evals/<skill>/, outside the skill folders, so an installed
# skill carries none of them. docs/contributing.md#evaluations says which case
# to run for which change.
.PHONY: check sync lint-templates test-coverage-diff-vitest eval-agent eval-muse eval-agy

check:
	sh scripts/check-frontmatter.sh
	sh scripts/check-skill-size.sh
	sh scripts/test-sync-shared.sh
	sh scripts/test-eval-scripts.sh
	sh scripts/test-adoption-check.sh
	sh scripts/test-handoff-probe.sh
	sh scripts/test-rule-coverage.sh
	sh scripts/test-python-rules.sh
	sh scripts/test-python-coverage.sh
	sh scripts/test-python-lint-baseline.sh
	sh scripts/test-go-coverage.sh
	sh scripts/test-typescript-coverage.sh
	sh scripts/test-coverage-diff.sh
	sh scripts/test-typescript-gates.sh
	sh scripts/test-secrets.sh
	sh scripts/test-mutation-reports.sh
	sh scripts/test-lint-baseline.sh
	sh scripts/test-skipped-tests.sh
	sh scripts/test-gate-inventory.sh
	sh scripts/sync-shared.sh --check

sync:
	sh scripts/sync-shared.sh

lint-templates:
	sh scripts/test-lint-templates.sh

test-coverage-diff-vitest:
	sh scripts/test-coverage-diff-vitest.sh

EVAL_SKILL  ?= skills/better-code-typescript
EVAL_RUNS   ?= 1
EVAL_CASE   ?= *
EVAL_NAME   = $(notdir $(patsubst %/,%,$(EVAL_SKILL)))
EVAL_CASES  = evals/$(EVAL_NAME)

# scripts/eval-agent.sh runs the cases, grades what each run left behind with
# scripts/eval-grade.py, and runs scripts/adoption-check.sh for an adoption
# case. Results go to evals/<skill>/results/<agent>-latest/.
AGENT_RESULT = $(EVAL_CASES)/results/$(AGENT)-latest

eval-agent:
	@[ -n "$(AGENT)" ] || { echo "eval-agent: set AGENT, one of: $(basename $(notdir $(wildcard scripts/agents/*.sh)))" >&2; exit 1; }
	rm -rf $(AGENT_RESULT)
	EVAL_RUNS=$(EVAL_RUNS) EVAL_CASE='$(EVAL_CASE)' sh scripts/eval-agent.sh $(AGENT) $(EVAL_SKILL) $(AGENT_RESULT)

eval-muse:
	@$(MAKE) --no-print-directory eval-agent AGENT=muse

eval-agy:
	@$(MAKE) --no-print-directory eval-agent AGENT=agy
