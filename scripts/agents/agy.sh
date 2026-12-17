# Antigravity adapter for scripts/eval-agent.sh (sourced; see that script).
# agy runs in its own sandbox (--sandbox). Headless agy refuses every tool call
# it would have to ask about (including shell commands and reading/writing
# dotfiles like .npmrc), so the run passes session-only allow-rules through
# --settings; nothing is saved to agy's settings. A command that needs to leave
# the sandbox, as a database test does, still ends in a refusal.
AGENT_BIN=agy
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${AGY_MODEL:-gemini-4-neon-high}
AGENT_EFFORT=${AGY_EFFORT:-high}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" agy -p "$(cat "$1")" --output-format stream-json \
    --model "$AGENT_MODEL" --effort "$AGENT_EFFORT" \
    --sandbox --settings '{"permissions":{"allow":["command(*)","read_file(*)","write_file(*)","edit_file(*)"]}}' < /dev/null
}

# agent_final TRACE_FILE: the text of the last result event, or nothing.
agent_final() {
  jq -rs '[.[] | select(.event? == "result")] | last | .result.response // "" | strings' "$1"
}
