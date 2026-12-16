# DeepSeek Harness adapter for scripts/eval-agent.sh (sourced; see that script).
# Runs the CLI the desktop app bundles, `dsh --profile headless --json`, from
# its --help (0.2.2-rc.5). Uses `--permission-mode workspace-write
# --approval-policy never` so writes stay inside the workspace, temp folders and
# the usual package caches (via --add-dir), with network on. Model and effort go
# in a --patch overlay written to the trace folder; your profile is not changed.
# Set DSH_PATCH to an extra patch file (for example a BYOK llm-pi-ai provider
# overlay) applied before the model overlay.
# DSH_AGENTS_HOME points at an empty folder so your personal ~/.agents/skills/
# is left out.
AGENT_BIN=${DSH_BIN:-dsh}
if ! command -v "$AGENT_BIN" > /dev/null && [ -x "/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh" ]; then
  AGENT_BIN="/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh"
fi
AGENT_SKILLS=.dsh/skills
AGENT_MODEL=${DSH_MODEL:-deepseek-flash}
AGENT_EFFORT=${DSH_EFFORT:-high}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  prompt=$1 td=$2 tmo=$3
  mkdir -p "$td/agents-home"
  printf -- '- id: agent-default-model\n  name: "@deepseek-ai/dsh-agent-default-model"\n  config:\n    provider: %s\n    model: %s\n    reasoningEffort: %s\n' \
    "${DSH_PROVIDER:-deepseek-account}" "$AGENT_MODEL" "$AGENT_EFFORT" > "$td/model.patch.yml"
  set -- "$AGENT_BIN" --profile headless
  [ -z "${DSH_PATCH:-}" ] || set -- "$@" --patch "$DSH_PATCH"
  set -- "$@" --patch "$td/model.patch.yml" \
    --json --permission-mode workspace-write --approval-policy never
  for p in "$HOME/Library/Caches" "$HOME/go" "$HOME/.npm" "$HOME/.cache" "$HOME/.local/share/uv"; do
    [ -d "$p" ] && set -- "$@" --add-dir "$(cd "$p" && pwd -P)"
  done
  DSH_AGENTS_HOME="$td/agents-home" timeout "$tmo" "$@" - < "$prompt"
}

# agent_final TRACE_FILE: the text of the last final event, or nothing.
agent_final() {
  jq -rs '[.[] | select(.type? == "final")] | last | .text // "" | strings' "$1"
}
