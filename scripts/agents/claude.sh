# Claude Code adapter for scripts/eval-agent.sh (sourced; see that script).
# `make eval` (`claude plugin eval`, offline sandbox, its own judge) stays the
# run the README's Claude Code results rest on; this adapter runs Claude Code
# the way the other agents run, so their results compare like for like.
# --setting-sources project,local leaves out your user settings, and with them
# your personal skills (~/.claude/skills) and plugins; --strict-mcp-config
# leaves out your MCP servers. Bash runs in Claude Code's sandbox, writes kept
# to the workspace, with the package registries the skills use allowed.
# Skill loads: its Skill tool, or a Read or Bash call that opens SKILL.md
# (parse_claude in eval-grade.py).
AGENT_BIN=claude
# Instruction files above the workspace are left out: claude_settings below.
AGENT_INSTRUCTIONS=excluded
AGENT_SKILLS=.claude/skills
# Claude Code's own record of the files it wrote.
AGENT_LEAVES=.claude/.cc-writes
AGENT_MODEL=${CLAUDE_MODEL:-claude-opus-5-5}
AGENT_EFFORT=${CLAUDE_EFFORT:-medium}

CLAUDE_SANDBOX='{"sandbox":{"enabled":true,"autoAllowBashIfSandboxed":true,"allowUnsandboxedCommands":false,
"network":{"allowedDomains":["proxy.golang.org","sum.golang.org","storage.googleapis.com",
"registry.npmjs.org","pypi.org","files.pythonhosted.org","github.com","objects.githubusercontent.com"]}}}'

# Claude Code reads AGENTS.md and CLAUDE.md in every folder above its working
# directory, this checkout's own included: claudeMdExcludes leaves out each
# one above the workspace (instruction_files in eval-agent.sh).
claude_settings() {
  instruction_files . | jq -R . | jq -sc --argjson s "$CLAUDE_SANDBOX" '$s + {claudeMdExcludes: .}'
}

# agent_run PROMPT_FILE TRACE_DIR TIMEOUT
agent_run() {
  timeout "$3" claude -p --output-format stream-json --verbose \
    --model "$AGENT_MODEL" --effort "$AGENT_EFFORT" \
    --setting-sources project,local --strict-mcp-config \
    --permission-mode bypassPermissions --settings "$(claude_settings)" < "$1"
}
