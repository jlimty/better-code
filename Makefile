# Repo gates: skill frontmatter, then the sync and eval-script tests, a test suite
# for every executable gate template (docs/contributing.md#gate-tests), the
# template inventory, then drift between shared/ and the skills.
#   make check      repo gates (CI runs this)
#   make sync       rewrite the generated blocks and shared template copies
#   make eval-agent AGENT=<name>  run a skill's eval cases with one agent through
#                   scripts/eval-agent.sh and its adapter scripts/agents/<name>.sh
#                   (claude, codex, copilot, dsh, agy, muse); manual, uses your login.
#                   EVAL_SKILL=skills/better-code-python or skills/better-code-typescript
#                   picks the skill (Go by default); EVAL_SET=brownfield the cases in a
#                   repository that already has code, all for both, greenfield by
#                   default; EVAL_CASE names one case; EVAL_RUNS repeats each. The
#                   adapter's env vars (CODEX_MODEL, CODEX_EFFORT, ...) pick the model.
#   make eval-gates-agent AGENT=<name>  the check command of each project from the
#                   last eval-agent run with that agent, in GitHub Actions (pushes a
#                   short-lived eval/* branch; RESULT=<dir> picks another result)
#   make eval-muse, eval-gates-muse, eval-agy, eval-gates-agy  the same with
#                   AGENT=muse or AGENT=agy
# Eval cases live in evals/<skill>/, outside the skill folders, so an installed
# skill carries none of them. docs/contributing.md#evaluations says which case
# to run for which change.
.PHONY: check sync eval-agent eval-gates-agent \
	eval-muse eval-gates-muse eval-agy eval-gates-agy

check:
	sh scripts/check-frontmatter.sh
	sh scripts/test-sync-shared.sh
	sh scripts/test-eval-scripts.sh
	sh scripts/test-adoption-check.sh
	sh scripts/test-handoff-probe.sh
	sh scripts/test-rule-coverage.sh
	sh scripts/test-python-rules.sh
	sh scripts/test-python-coverage.sh
	sh scripts/test-go-coverage.sh
	sh scripts/test-typescript-coverage.sh
	sh scripts/test-typescript-gates.sh
	sh scripts/test-secrets.sh
	sh scripts/test-mutation-reports.sh
	sh scripts/test-skipped-tests.sh
	sh scripts/test-gate-inventory.sh
	sh scripts/sync-shared.sh --check

sync:
	sh scripts/sync-shared.sh

EVAL_SKILL  ?= skills/better-code-go
EVAL_RUNS   ?= 1
EVAL_CASE   ?= *
EVAL_SET    ?= greenfield
EVAL_NAME   = $(notdir $(patsubst %/,%,$(EVAL_SKILL)))
EVAL_CASES  = evals/$(EVAL_NAME)

# scripts/eval-agent.sh runs the cases and grades them with scripts/eval-grade.py
# (Claude Haiku judges the llm graders unless EVAL_JUDGE names another CLI),
# runs scripts/adoption-check.sh for an adoption case, and lays the workspaces
# out for eval-push.sh. Results go to evals/<skill>/results/<agent>-latest/.
AGENT_RESULT = $(EVAL_CASES)/results/$(AGENT)-latest

eval-agent:
	@[ -n "$(AGENT)" ] || { echo "eval-agent: set AGENT, one of: $(basename $(notdir $(wildcard scripts/agents/*.sh)))" >&2; exit 1; }
	rm -rf $(AGENT_RESULT)
	EVAL_RUNS=$(EVAL_RUNS) EVAL_CASE='$(EVAL_CASE)' EVAL_SET=$(EVAL_SET) sh scripts/eval-agent.sh $(AGENT) $(EVAL_SKILL) $(AGENT_RESULT)

eval-gates-agent:
	@[ -n "$(AGENT)" ] || { echo "eval-gates-agent: set AGENT" >&2; exit 1; }
	sh scripts/eval-push.sh $(or $(RESULT),$(AGENT_RESULT))

eval-muse:
	@$(MAKE) --no-print-directory eval-agent AGENT=muse

eval-gates-muse:
	@$(MAKE) --no-print-directory eval-gates-agent AGENT=muse

eval-agy:
	@$(MAKE) --no-print-directory eval-agent AGENT=agy

eval-gates-agy:
	@$(MAKE) --no-print-directory eval-gates-agent AGENT=agy
