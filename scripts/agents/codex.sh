# Codex adapter for scripts/eval-agent.sh (sourced; see that script).
# `codex exec --json` in the workspace-write sandbox with approvals off, from
# `codex exec --help` (codex-cli 0.175.0). The sandbox's network access is
# turned on, as for the README's Codex Python results, so the agent can
# download dependencies like the other agents here; its sandbox still blocks
# local ports. --ignore-user-config and --ignore-rules leave out your
# config.toml and rules; plugins, apps, hooks and memories are disabled, and
# every skill in ~/.agents/skills and ~/.codex/skills (system skills included)
# is turned off through skills.config. Codex has no skill tool: a skill load is
# a shell command that names SKILL.md (parse_codex in eval-grade.py).
# CODEX_MODEL is passed only when set: on a ChatGPT account in December 2026
# Codex refused gpt-6.2-sol (the README's model) and gpt-6.1-terra, so the
# default is the account's own model.
AGENT_BIN=codex
# Codex reads AGENTS.md only from the workspace's own git root down.
AGENT_INSTRUCTIONS=not-read
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${CODEX_MODEL:-}
AGENT_EFFORT=${CODEX_EFFORT:-medium}

# The skills.config override that turns off each personal skill.
codex_skills_off() {
  for f in "$HOME"/.agents/skills/*/SKILL.md "$HOME"/.codex/skills/*/SKILL.md "$HOME"/.codex/skills/.system/*/SKILL.md; do
    [ -f "$f" ] && printf '{path=%s,enabled=false}\n' "$(jq -Rn --arg p "$f" '$p')"
  done | paste -sd, - | sed 's/^/skills.config=[/; s/$/]/'
}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  prompt=$1 td=$2 tmo=$3
  set --
  [ -z "$AGENT_MODEL" ] || set -- -m "$AGENT_MODEL"
  timeout "$tmo" codex exec --json --ignore-user-config --ignore-rules --ephemeral \
    --disable plugins --disable apps --disable hooks --disable memories \
    --skip-git-repo-check -s workspace-write \
    -c sandbox_workspace_write.network_access=true -c 'approval_policy="never"' \
    -c "model_reasoning_effort=\"$AGENT_EFFORT\"" -c "$(codex_skills_off)" \
    -o "$td/final.txt" "$@" - < "$prompt"
}
