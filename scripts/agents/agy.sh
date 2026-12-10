# Antigravity adapter for scripts/eval-agent.sh (sourced; see that script).
# Moved from scripts/agy-eval.sh on the unmerged agy-eval branch, which can be
# deleted when this lands. agy runs in its own sandbox (--sandbox). Headless agy
# refuses every shell command it would have to ask about, so the run gets one
# session-only allow-rule, command(*), through --settings; nothing is saved to
# agy's settings. A command that needs to leave the sandbox, as a database test
# does, still ends in a refusal. Skill loads: agy has no skill tool, so a
# finished view_file, read_file or run_command that names SKILL.md
# (parse_agy in eval-grade.py).
AGENT_BIN=agy
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${AGY_MODEL:-gemini-4-neon-high}
AGENT_EFFORT=${AGY_EFFORT:-high}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" agy -p "$(cat "$1")" --output-format stream-json \
    --model "$AGENT_MODEL" --effort "$AGENT_EFFORT" \
    --sandbox --settings '{"permissions":{"allow":["command(*)"]}}' < /dev/null
}
