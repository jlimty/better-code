# Repo gates: skill frontmatter, then the sync, eval-script and probe-scoring tests, a test suite
# for every executable gate template (docs/contributing.md#gate-tests), the
# template inventory, then drift between shared/ and the skills.
#   make check      repo gates (CI runs this)
#   make eval       regression evals, no baseline arm (manual; uses your Claude login;
#                   EVAL_SKILL=skills/better-code-python or skills/better-code-typescript
#                   for that skill's cases; EVAL_SET=brownfield for the cases in a
#                   repository that already has code, all for both, greenfield by default)
#   make eval-full  the same with the no-skill baseline arm, for new or changed graders
#   make eval-gates make check on each with-skill project, in GitHub Actions (pushes a
#                   short-lived eval/* branch; RESULT=<path> picks another eval result)
#   make eval-clean delete caches, temp files and installed dependencies from an
#                   eval's kept run directories (eval and eval-full do this once they finish;
#                   RESULT=<path> picks another eval result)
#   make eval-agent AGENT=<name>  the same cases with another agent through
#                   scripts/eval-agent.sh and its adapter scripts/agents/<name>.sh
#                   (claude, codex, copilot, dsh, agy, muse); the adapter's env vars
#                   (CODEX_MODEL, CODEX_EFFORT, ...) pick the model, EVAL_RUNS,
#                   EVAL_CASE and EVAL_SET work as for eval
#   make eval-gates-agent AGENT=<name>  eval-gates for the projects of the last
#                   eval-agent run with that agent
#   make eval-muse, eval-gates-muse, eval-agy, eval-gates-agy  the same with
#                   AGENT=muse or AGENT=agy
# Eval cases live in evals/<skill>/, outside the skill folders, so an installed
# skill carries none of them. `claude plugin eval` wants them below the skill,
# so eval-stage copies the skill and its cases into .eval-stage/ first.
.PHONY: check sync eval eval-full eval-gates eval-clean eval-stage eval-agent eval-gates-agent \
	eval-muse eval-gates-muse eval-agy eval-gates-agy

check:
	sh scripts/check-frontmatter.sh
	sh scripts/test-sync-shared.sh
	sh scripts/test-eval-scripts.sh
	sh scripts/test-probe-attribution.sh
	python3 -I -B scripts/test-probe-evidence.py
	sh scripts/test-rule-coverage.sh
	sh scripts/test-python-rules.sh
	sh scripts/test-python-coverage.sh
	sh scripts/test-go-coverage.sh
	sh scripts/test-typescript-coverage.sh
	sh scripts/test-typescript-gates.sh
	sh scripts/test-jvm-rust-coverage.sh
	sh scripts/test-mutation-reports.sh
	sh scripts/test-skipped-tests.sh
	sh scripts/test-disabled-tests.sh
	sh scripts/test-gate-inventory.sh
	sh scripts/sync-shared.sh --check

sync:
	sh scripts/sync-shared.sh

EVAL_SKILL  ?= skills/better-code-go
EVAL_RUNS   ?= 1
EVAL_CASE   ?= *
EVAL_SET    ?= greenfield
# The model and effort the README's Claude Code results are meant to hold for.
# `claude plugin eval` has no effort flag and otherwise takes effortLevel from
# ~/.claude/settings.json, so EVAL_RUN sets it through CLAUDE_CODE_EFFORT_LEVEL.
EVAL_MODEL  ?= claude-opus-5-5
EVAL_EFFORT ?= medium
EVAL_NAME   = $(notdir $(patsubst %/,%,$(EVAL_SKILL)))
EVAL_CASES  = evals/$(EVAL_NAME)
EVAL_STAGE  = .eval-stage/$(EVAL_NAME)
EVAL_RESULT ?= $(EVAL_CASES)/results/latest.json
# The folders above the eval tool's run directories (/tmp/e-*/home/cwd).
EVAL_TMP_DIRS ?= / /private /private/tmp /tmp
# No network grant for the Go proxy: tried, but Go's TLS check fails inside the
# sandbox and module zips redirect to storage.googleapis.com. Dependencies the
# agent could not fetch are filled in by the CI gate check (scripts/eval-deps.sh).
EVAL_FLAGS = --scaffold --model $(EVAL_MODEL) \
	--allow-tools Bash Write Edit \
	--keep-temp --no-publish --trust-plugin \
	--runs $(EVAL_RUNS) -j 3 --max-cost-usd 30 \
	--case '$(EVAL_CASE)' --json $(EVAL_RESULT)

# The eval tool writes its reports below the staged skill and refuses a linked
# results folder, so EVAL_RUN copies them back to evals/<skill>/results/ and
# keeps the tool's exit status. Grading is done by then, so it also deletes the
# per-run caches, temp files and installed dependencies from the kept
# directories (scripts/eval-clean.sh); the workspaces stay for eval-gates.
eval-stage:
	[ -f $(EVAL_SKILL)/SKILL.md ] || { echo "eval: no skill at $(EVAL_SKILL)" >&2; exit 1; }
	@# `claude plugin eval` runs each case under /tmp, and Claude Code reads
	@# AGENTS.md and CLAUDE.md in every folder above its working directory: one
	@# left in /tmp by another run would reach every case.
	@for d in $(EVAL_TMP_DIRS); do for f in AGENTS.md CLAUDE.md CLAUDE.local.md .claude/CLAUDE.md; do \
	  if [ -f "$${d%/}/$$f" ]; then echo "eval: $${d%/}/$$f would reach every case's agent; move it away first" >&2; exit 1; fi; \
	done; done
	[ -d $(EVAL_CASES) ] || { echo "eval: no cases at $(EVAL_CASES)" >&2; exit 1; }
	rm -rf $(EVAL_STAGE)
	mkdir -p $(EVAL_STAGE)/evals $(EVAL_CASES)/results $(dir $(EVAL_RESULT))
	cp -R $(EVAL_SKILL)/. $(EVAL_STAGE)/
	cp -R $(EVAL_CASES)/. $(EVAL_STAGE)/evals/
	rm -rf $(EVAL_STAGE)/evals/results
	@# Only the cases scripts/eval-cases.sh picks (EVAL_SET, EVAL_CASE) are staged,
	@# without their verify/ folders: hidden checks the agent must not read.
	@cases=$$(EVAL_SET=$(EVAL_SET) EVAL_CASE='$(EVAL_CASE)' sh scripts/eval-cases.sh $(EVAL_CASES)) || exit 1; \
	[ -n "$$cases" ] || { echo "eval: no $(EVAL_SET) cases match '$(EVAL_CASE)' (EVAL_SET=greenfield, brownfield or all)" >&2; exit 1; }; \
	for d in $(EVAL_STAGE)/evals/*/; do \
	  c=$$(basename "$$d"); { [ -f "$$d/case.yaml" ] || [ -f "$$d/prompt.md" ]; } || continue; \
	  printf '%s\n' "$$cases" | grep -qx "$$c" || rm -rf "$$d"; \
	done; \
	rm -rf $(EVAL_STAGE)/evals/*/verify; \
	echo "eval: staged $$(printf '%s\n' "$$cases" | tr '\n' ' ')"

EVAL_RUN = status=0; CLAUDE_CODE_EFFORT_LEVEL=$(EVAL_EFFORT) claude plugin eval $(EVAL_STAGE) --ablation $(1) $(EVAL_FLAGS) || status=$$?; \
	if [ -d $(EVAL_STAGE)/evals/results ]; then cp -R $(EVAL_STAGE)/evals/results/. $(EVAL_CASES)/results/; fi; \
	if [ -f $(EVAL_RESULT) ]; then sh scripts/eval-clean.sh $(EVAL_RESULT) || true; fi; \
	exit $$status

eval: eval-stage
	@$(call EVAL_RUN,none)

eval-full: eval-stage
	@$(call EVAL_RUN,with-without)

eval-gates:
	sh scripts/eval-gates.sh $(or $(RESULT),$(EVAL_RESULT)) $(EVAL_CASES)

eval-clean:
	sh scripts/eval-clean.sh $(or $(RESULT),$(EVAL_RESULT))

# Other agents run the same cases with scripts/eval-agent.sh, which grades them
# with scripts/eval-grade.py (the same graders; Claude Haiku judges unless
# EVAL_JUDGE names another CLI) and lays the
# workspaces out for eval-push.sh. Results go to evals/<skill>/results/<agent>-latest/.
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
