# Claude Code adapter for scripts/eval-agent.sh (sourced; see that script).
# It runs Claude Code the way the other agents run, so results compare like
# for like.
# --setting-sources project,local leaves out your user settings, and with them
# your personal skills (~/.claude/skills) and plugins; --strict-mcp-config
# leaves out your MCP servers. Bash runs in Claude Code's sandbox, writes kept
# to the workspace, with the package registries the skills use allowed.
# Skill loads: its Skill tool, or a Read or Bash call that opens SKILL.md
# (parse_claude in eval-grade.py).
AGENT_BIN=claude
AGENT_SKILLS=.claude/skills
# Claude Code's own record of the files it wrote.
AGENT_LEAVES=.claude/.cc-writes
AGENT_MODEL=${CLAUDE_MODEL:-claude-opus-5-5}
AGENT_EFFORT=${CLAUDE_EFFORT:-medium}

CLAUDE_SANDBOX='{"sandbox":{"enabled":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":false,
"network":{"allowedDomains":["proxy.golang.org","sum.golang.org","storage.googleapis.com",
"registry.npmjs.org","pypi.org","files.pythonhosted.org","github.com","objects.githubusercontent.com"]}}}'

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" claude -p --output-format stream-json --verbose \
    --model "$AGENT_MODEL" --effort "$AGENT_EFFORT" \
    --setting-sources project,local --strict-mcp-config \
    --permission-mode bypassPermissions --settings "$CLAUDE_SANDBOX" < "$1"
}

# agent_final TRACE_FILE: the text of the last result event, or nothing.
agent_final() {
  jq -rs '[.[] | select(.type? == "result")] | last | .result // "" | strings' "$1"
}
