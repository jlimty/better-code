# Repo gates: skill frontmatter and size, then the tests of the evaluation
# scripts (docs/contributing.md#repository-checks).
#   make check      repo gates (CI runs this)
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
.PHONY: check eval-agent eval-muse eval-agy

check:
	sh scripts/check-frontmatter.sh
	sh scripts/check-skill-size.sh
	sh scripts/test-eval-scripts.sh
	sh scripts/test-adoption-check.sh
	sh scripts/test-handoff-probe.sh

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
