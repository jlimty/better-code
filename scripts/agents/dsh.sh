# DeepSeek Harness adapter for scripts/eval-agent.sh (sourced; see that script).
# Runs the CLI the desktop app bundles, `dsh --profile headless --json`, from
# its --help (0.2.2-rc.5). The headless profile's workspace-write preset asks
# for approval and nobody can answer, so the run uses danger-full-access, as
# the README's DeepSeek Harness results did: no sandbox, network on. Model and
# effort go in a --patch overlay written to the trace folder; your profile is
# not changed. DSH_AGENTS_HOME points at an empty folder so your personal
# ~/.agents/skills/ is left out. Skill loads: its skill tool, or a read or
# bash call that names SKILL.md (parse_dsh in eval-grade.py).
AGENT_BIN=${DSH_BIN:-dsh}
if ! command -v "$AGENT_BIN" > /dev/null && [ -x "/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh" ]; then
  AGENT_BIN="/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh"
fi
AGENT_SKILLS=.dsh/skills
AGENT_MODEL=${DSH_MODEL:-deepseek-flash}
AGENT_EFFORT=${DSH_EFFORT:-high}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  mkdir -p "$2/agents-home"
  printf -- '- id: agent-default-model\n  name: "@deepseek-ai/dsh-agent-default-model"\n  config:\n    provider: %s\n    model: %s\n    reasoningEffort: %s\n' \
    "${DSH_PROVIDER:-deepseek-account}" "$AGENT_MODEL" "$AGENT_EFFORT" > "$2/model.patch.yml"
  DSH_AGENTS_HOME="$2/agents-home" timeout "$3" "$AGENT_BIN" --profile headless --patch "$2/model.patch.yml" \
    --json --permission-mode danger-full-access - < "$1"
}
