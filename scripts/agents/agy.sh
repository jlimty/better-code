# Antigravity adapter for scripts/eval-agent.sh (sourced; see that script).
# agy runs in its own sandbox (--sandbox), and headless agy refuses every tool
# call it would have to ask about, so the run passes session-only allow-rules
# through --settings; nothing is saved to agy's settings. Its sandbox follows
# those rules (agy 1.6.4): read_url opens the network for shell commands, and
# write_file with a path makes that path writable. Writes are kept to the
# workspace and the usual package caches. A command that needs to leave the
# sandbox, as a database test does, still ends in a refusal. --no-server keeps
# the run out of a shared agy server. Plugins you installed in agy stay on.
AGENT_BIN=agy
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${AGY_MODEL:-gemini-4-neon-high}
AGENT_EFFORT=${AGY_EFFORT:-high}

# The session's rules: one JSON object for --settings.
agy_rules() {
  set -- "write_file($(pwd -P))" "edit_file($(pwd -P))"
  for d in .npm go Library/Caches Library/pnpm .cache .local/share/uv; do set -- "$@" "write_file($HOME/$d)"; done
  jq -nc '{permissions: {allow: (["command(*)", "read_file(*)", "read_url(*)"] + $ARGS.positional)}}' --args "$@"
}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" agy --no-server -p "$(cat "$1")" --output-format stream-json \
    --model "$AGENT_MODEL" --effort "$AGENT_EFFORT" \
    --sandbox --settings "$(agy_rules)" < /dev/null
}

# agent_final TRACE_FILE: the text of the last result event, or nothing.
agent_final() {
  jq -rs '[.[] | select(.event? == "result")] | last | .result.response // "" | strings' "$1"
}
