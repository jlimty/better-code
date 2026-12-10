# Muse Code adapter for scripts/eval-agent.sh (sourced; see that script).
# Tested on real runs. Muse's sandbox stays on with its default network mode,
# which reaches package registries. The run leaves out your personal skills and
# rules from ~/.claude and ~/.codex (--no-foreign-personal-context); it reads a
# project's .agents/skills/ only in a trusted workspace (--trust-workspace).
# Skill loads: its read_skill tool, or a read_file or shell command that opens
# SKILL.md (parse_muse in eval-grade.py).
AGENT_BIN=muse
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${MUSE_MODEL:-muse-wonder-1.0}
AGENT_EFFORT=${MUSE_EFFORT:-medium}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" muse exec --json \
    --model "$AGENT_MODEL" --reasoning-effort "$AGENT_EFFORT" \
    --trust-workspace --no-foreign-personal-context --approval-mode never \
    --disable-web-tools --user-input-auto-resolve --disable-request-user-input \
    --prompt-file "$1"
}
