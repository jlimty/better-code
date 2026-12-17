# GitHub Copilot CLI adapter for scripts/eval-agent.sh (sourced; see that
# script). `copilot -p --output-format json`, from `copilot --help` (1.0.126).
# Copilot CLI has no sandbox of its own, so on macOS the run is wrapped in
# sandbox-exec, as the later December 2026 Copilot runs were: writes kept to the
# workspace, temp folders, Copilot's own state and the usual package caches,
# network on. COPILOT_SANDBOX=0 turns the wrapper off. The default model is
# `auto` (the one Copilot Free offers); for `deepseek-flash` through bring-your-
# own-key, set COPILOT_PROVIDER_BASE_URL and COPILOT_PROVIDER_API_KEY as
# `copilot help providers` says and COPILOT_MODEL=deepseek-flash. COPILOT_EFFORT
# is passed as --reasoning-effort only when set. Copilot has no switch to leave
# out personal skills (~/.copilot/skills, ~/.agents/skills); a better-code skill
# there would make the run meaningless, so the run refuses to start with one.
AGENT_BIN=copilot
AGENT_SKILLS=.agents/skills
AGENT_MODEL=${COPILOT_MODEL:-auto}
AGENT_EFFORT=${COPILOT_EFFORT:-}

copilot_profile() {
  printf '(version 1)\n(allow default)\n(deny file-write*)\n(allow file-write*\n'
  for p in "$1" /private/tmp /private/var/folders "$HOME/.copilot" "$HOME/Library/Caches" \
    "$HOME/Library/pnpm" "$HOME/go" "$HOME/.npm" "$HOME/.cache" "$HOME/.local/share/uv"; do
    printf '  (subpath "%s")\n' "$(cd "$p" 2> /dev/null && pwd -P || echo "$p")"
  done
  printf '  (regex #"^/dev/"))\n'
}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  for d in "$HOME"/.copilot/skills/better-code-* "$HOME"/.agents/skills/better-code-*; do
    if [ -e "$d" ]; then
      echo "copilot adapter: $d would load as a personal skill; move it away first" >&2
      return 2
    fi
  done
  td=$2 tmo=$3
  set -- copilot -p "$(cat "$1")" --output-format json --model "$AGENT_MODEL"
  [ -z "$AGENT_EFFORT" ] || set -- "$@" --reasoning-effort "$AGENT_EFFORT"
  set -- "$@" --allow-all-tools --no-ask-user --no-auto-update --no-remote --disable-builtin-mcps
  if [ "${COPILOT_SANDBOX:-1}" = 1 ] && command -v sandbox-exec > /dev/null; then
    copilot_profile "$(pwd -P)" > "$td/sandbox.sb"
    set -- sandbox-exec -f "$td/sandbox.sb" "$@"
  fi
  timeout "$tmo" "$@" < /dev/null
}

# agent_final TRACE_FILE: the content of the last non-empty assistant message, or nothing.
agent_final() {
  jq -rs '[.[] | select(.type? == "assistant.message" and (.data?.content? | type == "string") and (.data.content | length > 0))] | last | .data.content // "" | strings' "$1"
}
