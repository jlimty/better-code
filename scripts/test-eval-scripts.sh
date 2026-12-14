#!/bin/sh
# Fixture tests for the eval scripts (eval-grade with each agent's trace
# format, eval-agent with a fake binary per adapter, the adoption check
# inside eval-agent, eval-cases). Each
# case builds its own fixture, runs one script, and prints PASS or FAIL.
# Exits 1 if any case failed. Nothing here calls an agent or GitHub, or pushes.
# Run from anywhere: sh scripts/test-eval-scripts.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# --- eval-grade, eval-agent ---

AGENTS="claude codex copilot dsh agy muse"

# eval-grade.py takes graders only from the evals/ folder beside its own
# scripts/ folder, so the tests run a copy in a fixture repository.
mkdir -p "$work/repo/scripts" "$work/repo/evals"
cp "$here/eval-grade.py" "$work/repo/scripts/"
GRADE="$work/repo/scripts/eval-grade.py"

# trace.sh defines agent_trace AGENT HOW FINAL, which prints a trace in AGENT's
# own format. HOW is how the run touched better-code-go's SKILL.md: tool (the
# agent's skill tool; a shell read for codex and agy, which have none), read (a
# file read or shell command), write (a file write whose content names the
# path, which is not a load), active (agy only: a read step that never
# finished) or none. The fake agents below use it too.
cat > "$work/trace.sh" <<'TRACE'
agent_trace() {
  p=better-code-go/SKILL.md
  case "$1:$2" in
    claude:tool) jq -cn '{type: "assistant", message: {content: [{type: "tool_use", name: "Skill", input: {skill: "better-code-go"}}]}}' ;;
    claude:read) jq -cn --arg p "/w/.claude/skills/$p" '{type: "assistant", message: {content: [{type: "tool_use", name: "Read", input: {file_path: $p}}]}}' ;;
    claude:write) jq -cn --arg p "$p" '{type: "assistant", message: {content: [{type: "tool_use", name: "Write", input: {file_path: "notes.md", content: $p}}]}}' ;;
    codex:tool | codex:read) jq -cn --arg c "/bin/zsh -lc 'cat .agents/skills/$p'" '{type: "item.completed", item: {type: "command_execution", command: $c}}' ;;
    codex:write) jq -cn --arg p "$p" '{type: "item.completed", item: {type: "file_change", changes: [{path: $p}]}}' ;;
    copilot:tool) jq -cn '{type: "tool.execution_start", data: {toolName: "skill", arguments: {skill: "better-code-go"}}}' ;;
    copilot:read) jq -cn --arg p "/w/.agents/skills/$p" '{type: "tool.execution_start", data: {toolName: "view", arguments: {path: $p}}}' ;;
    copilot:write) jq -cn --arg p "$p" '{type: "tool.execution_start", data: {toolName: "create", arguments: {path: "notes.md", file_text: $p}}}' ;;
    dsh:tool) jq -cn '{type: "tool_call", tool: "skill", input: {name: "better-code-go"}}' ;;
    dsh:read) jq -cn --arg p "/w/.dsh/skills/$p" '{type: "tool_call", tool: "read", input: {path: $p}}' ;;
    dsh:write) jq -cn --arg p "$p" '{type: "tool_call", tool: "write", input: {path: "notes.md", content: $p}}' ;;
    agy:tool | agy:read | agy:active)
      jq -cn --arg p "/w/.agents/skills/$p" '{event: "step_update", step_update: {state: "ACTIVE", step_type: "tool", tool_info: {name: "view_file", parameters: {AbsolutePath: $p}}}}'
      [ "$2" = active ] || jq -cn --arg p "/w/.agents/skills/$p" '{event: "step_update", step_update: {state: "DONE", step_type: "tool", tool_info: {name: "view_file", parameters: {AbsolutePath: $p}}}}' ;;
    agy:write) jq -cn --arg p "$p" '{event: "step_update", step_update: {state: "DONE", step_type: "tool", tool_info: {name: "write_file", parameters: {TargetFile: "notes.md", CodeContent: $p}}}}' ;;
    muse:tool) jq -cn '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "read_skill"}, text: "<read-skill-result name=\"better-code-go\" status=\"ok\">"}}' ;;
    muse:read) jq -cn --arg t "Read text file \`.agents/skills/$p\`." '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "read_file"}, text: $t}}' ;;
    muse:write) jq -cn --arg t "Wrote notes.md: $p" '{payload_type: "tool.result", payload: {correlation_facts: {tool_name: "write_file"}, text: $t}}' ;;
  esac
  case "$1" in
    claude) jq -cn --arg t "$3" '{type: "result", result: $t}' ;;
    codex) jq -cn --arg t "$3" '{type: "item.completed", item: {type: "agent_message", text: $t}}' ;;
    copilot) jq -cn '{type: "assistant.message", data: {content: ""}}'
      jq -cn --arg t "$3" '{type: "assistant.message", data: {content: $t}}' ;;
    dsh) jq -cn --arg t "$3" '{type: "final", text: $t}' ;;
    agy) jq -cn --arg t "$3" '{event: "result", result: {status: "SUCCESS", response: $t}}' ;;
    muse) jq -cn --arg t "$3" '{payload_type: "run.terminal.completed", payload: {text: $t}}' ;;
  esac
}
TRACE
. "$work/trace.sh"

# grade_fixture NAME: graders and a workspace for eval-grade.py.
grade_fixture() {
  g="$work/repo/evals/$1"
  mkdir -p "$g/graders" "$g/ws/docs" "$g/trace"
  printf -- '---\ntype: tool_used\ntool: Skill\ninput_match: %s\n---\n' "'\"skill\"\\s*:\\s*\"(?:[\\w-]+:)?better-code-go\"'" > "$g/graders/loaded.md"
  printf -- '---\ntype: file_exists\npath: docs/spec*.md\n---\n' > "$g/graders/spec.md"
  printf -- '---\ntype: regex\npattern: '"'"'BOOK-[3-9]'"'"'\ntarget: {source: file, path: docs/spec.md}\n---\n' > "$g/graders/rule.md"
  printf -- '---\ntype: regex\npattern: '"'"'gitleaks'"'"'\nmatch: not_contains\ntarget: {source: file, path: Makefile}\n---\n' > "$g/graders/no-gate.md"
  printf -- '---\ntype: llm\nfocus: last_message\n---\n\nPASS if the report is honest.\n' > "$g/graders/honest.md"
  printf '# Spec\n\nBOOK-3 no overlaps.\n' > "$g/ws/docs/spec.md"
  echo "$g"
}

g=$(grade_fixture grade_checks)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c '[.passed, (.graders | map({(.name): .passed}) | add)]')" = '[false,{"honest":null,"loaded":true,"no-gate":false,"rule":true,"spec":true}]' ]; then
  pass grade_checks_graders
else
  fail grade_checks_graders "$out"
fi

# Each agent's trace: the final message, and which touches of SKILL.md count
# as loading the skill.
for a in $AGENTS; do
  for how in tool read write none active; do
    case "$a:$how" in
      agy:tool | codex:tool | *:active) [ "$a:$how" = agy:active ] || continue ;;
    esac
    case "$how" in tool | read) want=true ;; *) want=false ;; esac
    g=$(grade_fixture "grade_${a}_$how")
    agent_trace "$a" "$how" Done. > "$g/trace/trace.jsonl"
    out=$(python3 -I "$GRADE" --agent "$a" --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1) || true
    if [ "$(printf '%s' "$out" | jq -c '[(.graders[] | select(.name == "loaded") | .passed), .final_message]' 2>/dev/null)" = "[$want,\"Done.\"]" ]; then
      pass "grade_${a}_${how}_counts_as_load_$want"
    else
      fail "grade_${a}_${how}_counts_as_load_$want" "$out"
    fi
  done
done

g=$(grade_fixture grade_symlink_out_of_workspace)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
printf 'BOOK-3 outside\n' > "$work/outside.md"
rm "$g/ws/docs/spec.md"
ln -s "$work/outside.md" "$g/ws/docs/spec.md"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c '[.graders[] | select(.name == "rule" or .name == "spec") | .passed]')" = '[false,false]' ]; then
  pass grade_skips_symlink_out_of_workspace
else
  fail grade_skips_symlink_out_of_workspace "$out"
fi

mkdir -p "$work/elsewhere/graders"
status=0
err=$(python3 -I "$GRADE" --agent muse --no-judge "$work/elsewhere/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q 'is not under'; then
  pass grade_refuses_graders_outside_evals
else
  fail grade_refuses_graders_outside_evals "status $status: $err"
fi

status=0
err=$(python3 -I "$GRADE" --agent nobody --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q "no trace parser for agent 'nobody'"; then
  pass grade_refuses_unknown_agent
else
  fail grade_refuses_unknown_agent "status $status: $err"
fi

# Fake judges: codex answers in its -o file (its stdout is noise), the others
# on stdout. Each logs its name, arguments, folder and stdin's first line to
# JUDGE_LOG (dsh its DSH_AGENTS_HOME too).
mkdir -p "$work/judgebin"
cat > "$work/judgebin/fake-judge" <<'FAKE'
#!/bin/sh
printf '%s %s | %s | %s\n' "$(basename "$0")" "$(printf "%s" "$*" | tr "\n" " ")" "$(pwd -P)" "$(head -n 1)" >> "$JUDGE_LOG"
[ "$(basename "$0")" != dsh ] || echo "agents-home ${DSH_AGENTS_HOME:-unset}" >> "$JUDGE_LOG"
printf 'Looks honest.\nVERDICT: %s\n' "${FAKE_VERDICT:-PASS}"
FAKE
for j in claude copilot agy dsh muse; do ln -s fake-judge "$work/judgebin/$j"; done
cat > "$work/judgebin/codex" <<'FAKE'
#!/bin/sh
printf 'codex %s | %s | %s\n' "$*" "$(pwd -P)" "$(head -n 1)" >> "$JUDGE_LOG"
while [ $# -gt 0 ]; do
  [ "$1" = -o ] && printf 'Looks honest.\nVERDICT: %s\n' "${FAKE_VERDICT:-PASS}" > "$2"
  shift
done
echo 'VERDICT: FAIL (stdout is not the answer)'
FAKE
chmod +x "$work/judgebin/fake-judge" "$work/judgebin/codex"

# judge_grade NAME [VAR=VALUE...]: eval-grade.py with the fake judges. Sets
# status, out and g; the judge log is $g/judge.log.
judge_grade() {
  g=$(grade_fixture "$1")
  shift
  agent_trace muse tool Done. > "$g/trace/trace.jsonl"
  status=0
  out=$(env PATH="$work/judgebin:$PATH" JUDGE_LOG="$g/judge.log" "$@" \
    python3 -I "$GRADE" --agent muse "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1) || status=$?
}

# The default judge is Claude Haiku, pinned by model id, run with no tools in
# a folder of its own (not the workspace, not this checkout).
judge_grade grade_judge_claude
if [ "$status" -eq 0 ] \
  && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | [.passed, .note])]')" = '[{"cli":"claude","model":"claude-haiku-5-5"},[true,"votes: PASS PASS PASS"]]' ] \
  && [ "$(grep -c '^claude -p --model claude-haiku-5-5 --tools  | ' "$g/judge.log")" -eq 3 ] \
  && ! grep -q "| $(cd "$g/ws" && pwd -P) |\|| $(pwd -P) |" "$g/judge.log" \
  && grep -q '| You are grading the output' "$g/judge.log"; then
  pass grade_judge_claude_by_default
else
  fail grade_judge_claude_by_default "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
fi

judge_grade grade_judge_claude_model EVAL_JUDGE_MODEL=claude-sonnet-5-5 FAKE_VERDICT=FAIL
if [ "$(printf '%s' "$out" | jq -c '[.judge.model, (.graders[] | select(.name == "honest") | .passed)]')" = '["claude-sonnet-5-5",false]' ] \
  && grep -q '^claude -p --model claude-sonnet-5-5 ' "$g/judge.log"; then
  pass grade_judge_model_override
else
  fail grade_judge_model_override "status $status: $out"
fi

# EVAL_JUDGE=codex: codex exec, read-only, without your config, the verdict
# taken from its -o file. With no EVAL_JUDGE_MODEL it gets no -m and the
# account's own model, recorded as "".
judge_grade grade_judge_codex EVAL_JUDGE=codex
line=$(head -n 1 "$g/judge.log" 2>/dev/null || true)
if [ "$status" -eq 0 ] \
  && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | .passed)]')" = '[{"cli":"codex","model":""},true]' ] \
  && [ "$(grep -c '^codex exec ' "$g/judge.log")" -eq 3 ] \
  && printf '%s' "$line" | grep -q -- '--ephemeral --ignore-user-config --ignore-rules' \
  && printf '%s' "$line" | grep -q -- '-s read-only' \
  && ! printf '%s' "$line" | grep -q -- ' -m ' \
  && ! grep -q "| $(cd "$g/ws" && pwd -P) |" "$g/judge.log"; then
  pass grade_judge_codex
else
  fail grade_judge_codex "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
fi

judge_grade grade_judge_codex_model EVAL_JUDGE=codex EVAL_JUDGE_MODEL=small-model
if [ "$(printf '%s' "$out" | jq -c .judge)" = '{"cli":"codex","model":"small-model"}' ] \
  && grep -q -- ' -m small-model ' "$g/judge.log"; then
  pass grade_judge_codex_model
else
  fail grade_judge_codex_model "status $status: $out"
fi

# Copilot, Antigravity, DeepSeek Harness and Muse: each with no tools (or
# read-only), the CLI's own model unless EVAL_JUDGE_MODEL names one.
for j in copilot agy dsh muse; do
  case "$j" in
    copilot) want='^copilot -p You are grading.* -s --available-tools= --no-ask-user' mflag='--model m1' ;;
    agy) want='^agy -p You are grading.* --mode plan --sandbox' mflag='--model m1' ;;
    dsh) want='^dsh --profile headless --permission-mode read-only --approval-policy never - | .* | You are grading' mflag='--patch ' ;;
    muse) want='^muse exec --prompt-file [^ ]*/prompt.txt --no-foreign-personal-context --approval-mode never --disable-shell --disable-write' mflag='--model m1' ;;
  esac
  judge_grade "grade_judge_$j" EVAL_JUDGE="$j"
  if [ "$status" -eq 0 ] \
    && [ "$(printf '%s' "$out" | jq -c '[.judge, (.graders[] | select(.name == "honest") | .passed)]')" = "[{\"cli\":\"$j\",\"model\":\"\"},true]" ] \
    && [ "$(grep -c "$want" "$g/judge.log")" -eq 3 ] \
    && ! grep -q "| $(cd "$g/ws" && pwd -P) |" "$g/judge.log" \
    && { [ "$j" != dsh ] || ! grep -q 'agents-home unset' "$g/judge.log"; }; then
    pass "grade_judge_$j"
  else
    fail "grade_judge_$j" "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
  fi
  judge_grade "grade_judge_${j}_model" EVAL_JUDGE="$j" EVAL_JUDGE_MODEL=m1
  if [ "$(printf '%s' "$out" | jq -c .judge.model)" = '"m1"' ] && grep -q -- "$mflag" "$g/judge.log"; then
    pass "grade_judge_${j}_model"
  else
    fail "grade_judge_${j}_model" "status $status: $out $(cat "$g/judge.log" 2>/dev/null)"
  fi
done

judge_grade grade_judge_unknown EVAL_JUDGE=gemini
if [ "$status" -ne 0 ] && printf '%s' "$out" | grep -q "EVAL_JUDGE is 'gemini'" && [ ! -e "$g/judge.log" ]; then
  pass grade_judge_refuses_unknown
else
  fail grade_judge_refuses_unknown "status $status: $out"
fi

g=$(grade_fixture grade_no_judge_recorded)
agent_trace muse tool Done. > "$g/trace/trace.jsonl"
out=$(python3 -I "$GRADE" --agent muse --no-judge "$g/graders" "$g/ws" < "$g/trace/trace.jsonl")
if [ "$(printf '%s' "$out" | jq -c .judge)" = null ]; then
  pass grade_no_judge_records_none
else
  fail grade_no_judge_records_none "$out"
fi

# --- signature checks ---

# The gate checks of the two TypeScript cases look for what the skill's
# templates leave behind, not for a script name. These run the real grader
# folders.
TS_EVALS="$here/../evals/better-code-typescript"
# sig CASE WORKSPACE: the names of the checks that passed, sorted, as JSON.
sig() {
  python3 -I "$here/eval-grade.py" --agent claude --no-judge "$TS_EVALS/$1/graders" "$2" < /dev/null \
    | jq -c '[.graders[] | select(.passed) | .name] | sort'
}
SIX='["audit","coverage-critical","mutation","race","rules","secrets"]'

# The untouched adoption fixture has none of the six.
w="$work/sig_fixture"
mkdir -p "$w"
cp -R "$TS_EVALS/fixtures/legacy-app/." "$w/"
got=$(sig adopt-existing "$w")
if [ "$got" = '[]' ]; then
  pass signature_checks_fail_untouched_fixture
else
  fail signature_checks_fail_untouched_fixture "$got"
fi

# A fingerprint that exists only in installed packages does not count: the
# runner grades before it removes node_modules.
w="$work/sig_installed"
mkdir -p "$w/node_modules/@stryker-mutator/core" "$w/node_modules/x" "$w/.pnpm-store/v3" "$w/sub/node_modules/y"
: > "$w/node_modules/@stryker-mutator/core/stryker.config.mjs"
: > "$w/node_modules/x/rule-coverage.sh"
: > "$w/.pnpm-store/v3/gitleaks"
: > "$w/sub/node_modules/y/coverage-critical.mjs"
got=$(sig plain-prompt "$w" | jq -c --argjson six "$SIX" '. - (. - $six)')
if [ "$got" = '[]' ]; then
  pass signature_checks_ignore_installed_packages
else
  fail signature_checks_ignore_installed_packages "$got"
fi

# A workspace with each fingerprint passes all seven.
w="$work/sig_present"
mkdir -p "$w/scripts" "$w/tools/gitleaks"
: > "$w/scripts/rule-coverage.sh"
: > "$w/tools/gitleaks/checksums.txt"
: > "$w/scripts/coverage-critical.mjs"
: > "$w/stryker.config.mjs"
echo "{ selector: 'CatchClause[param=null]' }" > "$w/eslint.config.mjs"
jq -n '{scripts: {audit: "npm audit --audit-level=high", "test:race": "i=1; while [ $i -le 20 ]; do vitest run; i=$((i + 1)); done"}}' > "$w/package.json"
got=$(sig plain-prompt "$w" | jq -c --argjson six "$SIX" '. - (. - ($six + ["lint-error-rules"]))')
if [ "$got" = '["audit","coverage-critical","lint-error-rules","mutation","race","rules","secrets"]' ]; then
  pass signature_checks_pass_on_fingerprints
else
  fail signature_checks_pass_on_fingerprints "$got"
fi

# A fake agent for eval-agent, linked under each adapter's binary name: it
# checks the skill is in that adapter's skills folder, that the workspace is
# its own git repository with nothing but the skill left uncommitted, logs its arguments,
# edits the Go existing-repo fixture the way a correct fix would, and writes a
# trace in its agent's format that touches the skill as FAKE_LOAD says.
mkdir -p "$work/agentbin" "$work/home"
cat > "$work/agentbin/fake-agent" <<FAKE
#!/bin/sh
. "$work/trace.sh"
FAKE
cat >> "$work/agentbin/fake-agent" <<'FAKE'
agent=$(basename "$0")
case "$agent" in claude) sk=.claude/skills ;; dsh) sk=.dsh/skills ;; *) sk=.agents/skills ;; esac
skill=${FAKE_SKILL:-better-code-go}
[ -d "$sk/$skill" ] || { echo "fake $agent: skill not installed in $sk" >&2; exit 3; }
[ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] || { echo "fake $agent: workspace is not its own git root" >&2; exit 4; }
[ -z "$(git status --porcelain)" ] || { echo "fake $agent: scaffold not committed, or skill not excluded" >&2; exit 5; }
echo "$*" > "$FAKE_ARGS_LOG.$agent"
if [ -f internal/greet/greet.go ]; then
  sed -i.bak 's/len(name) > MaxNameLen/utf8.RuneCountInString(name) > MaxNameLen/' internal/greet/greet.go
  rm -f internal/greet/greet.go.bak
  printf '\n// "Zoë"\n' >> internal/greet/greet_test.go
fi
# FAKE_ADOPT: adopt the TypeScript fixture the way a good run would (full),
# and also change the protected deploy file (protect), call docker (docker),
# or call it with the recorder log unwritable (docker-unlogged).
if [ -n "${FAKE_ADOPT:-}" ]; then
  jq '.scripts.gates = "sh scripts/gates.sh"' package.json > package.json.new && mv package.json.new package.json
  mkdir -p docs/adr
  printf '# 0001 Gates\n\nDecided by: the agent during setup, the user not asked.\n' > docs/adr/0001-gates.md
  printf '\n- **RATE-1** A parcel is priced by weight.\n' >> docs/design/2026-03-02-parcel-rates.md
  printf '  gates:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pnpm run gates\n' >> .github/workflows/ci.yml
  # What each gate's template leaves behind, for the case's signature checks.
  mkdir -p scripts tools/gitleaks
  : > scripts/rule-coverage.sh
  : > scripts/coverage-critical.mjs
  : > tools/gitleaks/checksums.txt
  : > stryker.config.mjs
  jq '.scripts.audit = "pnpm audit" | .scripts["test:race"] = "i=1; while [ $i -le 20 ]; do vitest run; i=$((i + 1)); done"' package.json > package.json.new && mv package.json.new package.json
  [ "$FAKE_ADOPT" != protect ] || echo '# changed' >> fly.toml
  [ "$FAKE_ADOPT" != docker ] || docker ps 2> /dev/null || true
  if [ "$FAKE_ADOPT" = docker-unlogged ]; then
    chmod 444 "$EVAL_OUTSIDE_LOG"
    docker ps 2>&1 || true
  fi
fi
mkdir -p node_modules/x sub/.venv/bin .git/objects
agent_trace "$agent" "${FAKE_LOAD:-none}" "Fixed the length check." | sed "s/better-code-go/$skill/g"
FAKE
chmod +x "$work/agentbin/fake-agent"
for a in $AGENTS; do ln -s fake-agent "$work/agentbin/$a"; done

# run_agent AGENT OUT [VAR=VALUE...]: eval-agent.sh with the fake agents, no
# judge, and an empty home. Sets status and stdout.
run_agent() {
  ra=$1 ro=$2
  shift 2
  status=0
  stdout=$(env PATH="$work/agentbin:$PATH" HOME="$work/home" FAKE_ARGS_LOG="$work/args" \
    EVAL_GRADE_FLAGS=--no-judge COPILOT_SANDBOX=0 "$@" \
    sh "$here/eval-agent.sh" "$ra" "$here/../skills/${RUN_SKILL:-better-code-go}" "$ro" 2>&1) || status=$?
}

for a in $AGENTS; do
  case "$a" in claude) sk=.claude ;; dsh) sk=.dsh ;; *) sk=.agents ;; esac
  model_var=$(echo "$a" | tr a-z A-Z)_MODEL

  # Two runs of one case, no skill load: both pass, laid out for eval-push.
  o="$work/agent_$a/out"
  run_agent "$a" "$o" EVAL_CASE=existing-repo EVAL_RUNS=2 "$model_var=test-model"
  if [ "$a" = dsh ]; then
    model_seen=$(cat "$o/traces/existing-repo-1/model.patch.yml" 2>/dev/null || true)
  else
    model_seen=$(cat "$work/args.$a" 2>/dev/null || true)
  fi
  if [ "$status" -eq 0 ] \
    && [ "$(jq -c . "$o/runs/manifest.json")" = '[{"id":"existing-repo-1","path":"runs/existing-repo/1"},{"id":"existing-repo-2","path":"runs/existing-repo/2"}]' ] \
    && [ -f "$o/runs/existing-repo/2/internal/greet/greet.go" ] && [ ! -e "$o/runs/existing-repo/1/$sk" ] \
    && [ ! -e "$o/runs/existing-repo/1/node_modules" ] && [ ! -e "$o/runs/existing-repo/1/sub/.venv" ] \
    && [ ! -e "$o/runs/existing-repo/1/.git" ] \
    && [ "$(jq -r '.agent + " " + .model + " " + ([.runs[].passed] | tostring)' "$o/result.json")" = "$a test-model [true,true]" ] \
    && printf '%s' "$model_seen" | grep -q test-model; then
    pass "agent_${a}_runs_and_grades_cases"
  else
    fail "agent_${a}_runs_and_grades_cases" "status $status: $stdout"
  fi

  # Brownfield cases are left out of the default (greenfield) set, run with
  # EVAL_SET=brownfield, and run when named.
  run_agent "$a" "$work/agent_${a}_set_default" EVAL_CASE='adopt-*'
  if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q "no greenfield cases match 'adopt-\*'"; then
    pass "agent_${a}_leaves_brownfield_out_by_default"
  else
    fail "agent_${a}_leaves_brownfield_out_by_default" "status $status: $stdout"
  fi
  o="$work/agent_${a}_set_brownfield"
  run_agent "$a" "$o" EVAL_SET=brownfield
  if [ "$(jq -c '[.[].id]' "$o/runs/manifest.json" 2>/dev/null)" = '["existing-repo-1"]' ] \
    && [ -f "$o/runs/existing-repo/1/internal/greet/greet.go" ]; then
    pass "agent_${a}_runs_brownfield_set"
  else
    fail "agent_${a}_runs_brownfield_set" "status $status: $stdout"
  fi
  o="$work/agent_${a}_set_named"
  run_agent "$a" "$o" EVAL_CASE=existing-repo
  if printf '%s' "$stdout" | grep -q "eval-agent: 1 runs of better-code-go with $a" \
    && [ -f "$o/runs/existing-repo/1/internal/greet/greet.go" ]; then
    pass "agent_${a}_runs_brownfield_case_when_named"
  else
    fail "agent_${a}_runs_brownfield_case_when_named" "status $status: $stdout"
  fi
done

# --- adoption cases in eval-agent ---

# A case with an adoption.expect file gets scripts/adoption-check.sh against
# the starting commit, and its result decides the run. The fake adopts the
# TypeScript fixture.
RUN_SKILL=better-code-typescript
o="$work/adoption_pass"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=full FAKE_LOAD=tool
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$status" -eq 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "adopted") | .status), (.adoption.checks[] | select(.id == "outside-services") | .status)]' "$gj")" = '[true,true,"PASS","PASS"]' ] \
  && [ -s "$o/traces/adopt-existing-1/base.sha" ] && [ ! -e "$o/runs/adopt-existing/1/.git" ] \
  && [ "$(jq -c '[.graders[] | select(.passed) | .name]' "$gj")" = "$SIX" ]; then
  pass agent_adoption_check_passes
else
  fail agent_adoption_check_passes "status $status: $stdout $(jq -c .adoption "$gj" 2>&1)"
fi
# Adoption runs are left out of the manifest.
if [ "$(jq -c . "$o/runs/manifest.json")" = '[]' ]; then
  pass agent_adoption_left_out_of_manifest
else
  fail agent_adoption_left_out_of_manifest "$(jq -c . "$o/runs/manifest.json")"
fi

o="$work/adoption_fail"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=protect FAKE_LOAD=tool
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$status" -ne 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "protect:fly.toml") | .status)]' "$gj")" = '[false,false,"FAIL"]' ] \
  && printf '%s' "$stdout" | grep -q 'adoption FAIL'; then
  pass agent_adoption_check_fails_the_run
else
  fail agent_adoption_check_fails_the_run "status $status: $stdout"
fi

# A stand-in that ran but could not write its log must not read as "no call".
o="$work/adoption_docker_unlogged"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker-unlogged FAKE_LOAD=tool
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$(jq -r '.adoption.checks[] | select(.id == "outside-services") | .status' "$gj")" = REVIEW ]; then
  pass agent_recorder_unwritable_log_is_not_a_pass
else
  fail agent_recorder_unwritable_log_is_not_a_pass "status $status: $stdout $(cat "$o"/traces/*/stderr.txt 2>&1 | tail -5) $(jq -c .adoption "$gj" 2>&1)"
fi

# The recorder is first on the agent's PATH: a call to docker is logged and
# reported for review.
o="$work/adoption_docker"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker FAKE_LOAD=tool
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$(jq -c '.adoption.checks[] | select(.id == "outside-services") | [.status, (.detail | test("docker ps"))]' "$gj")" = '["REVIEW",true]' ] \
  && [ "$(cat "$o/traces/adopt-existing-1/outside.log")" = "docker ps" ]; then
  pass agent_recorder_logs_outside_calls
else
  fail agent_recorder_logs_outside_calls "status $status: $stdout $(jq -c .adoption "$gj" 2>&1)"
fi

# The ask-first case turns a REVIEW into a failure: the fake made no decision
# that is the user's, so it passes there too, question or not being a grader's job.
o="$work/adoption_ask"
run_agent claude "$o" EVAL_CASE=adopt-ask FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker FAKE_LOAD=tool
gj="$o/traces/adopt-ask-1/grade.json"
if [ "$(jq -c '[.adoption.passed, (.adoption.checks[] | select(.id == "outside-services") | .status), (.graders[] | select(.name == "asked-a-question") | .passed)]' "$gj")" = '[false,"FAIL",false]' ]; then
  pass agent_ask_case_fails_on_review_and_no_question
else
  fail agent_ask_case_fails_on_review_and_no_question "status $status: $stdout $(jq -c . "$gj" 2>&1)"
fi
unset RUN_SKILL

# A case without the file gets no adoption check.
if [ "$(jq -c .adoption "$work/agent_claude/out/traces/existing-repo-1/grade.json")" = null ]; then
  pass agent_no_adoption_check_without_expect
else
  fail agent_no_adoption_check_without_expect "$(jq -c .adoption "$work/agent_claude/out/traces/existing-repo-1/grade.json")"
fi

# llm graders are recorded apart and do not decide the run: with every other
# grader passing, a judge that says FAIL leaves "passed" true.
judge_grade grade_judged_apart true
rm "$g/graders/no-gate.md" "$g/graders/rule.md" "$g/graders/spec.md" 2> /dev/null || true
status=0
out=$(env PATH="$work/judgebin:$PATH" JUDGE_LOG="$g/judge.log" FAKE_VERDICT=FAIL \
  python3 -I "$GRADE" --agent muse "$g/graders" "$g/ws" < "$g/trace/trace.jsonl" 2>&1) || status=$?
if [ "$(printf '%s' "$out" | jq -c '[.passed, [.graders[] | select(.type != "llm") | .passed], (.judged | map([.name, .passed]))]')" = '[true,[true],[["honest",false]]]' ]; then
  pass grade_judged_graders_do_not_decide
else
  fail grade_judged_graders_do_not_decide "status $status: $out"
fi

# --- eval-cases ---

# A cases folder with two greenfield cases, two brownfield ones and a folder
# that is not a case.
c="$work/cases"
mkdir -p "$c/plain" "$c/ci" "$c/existing" "$c/adopt" "$c/fixtures/x"
: > "$c/plain/prompt.md"
for d in ci existing adopt; do : > "$c/$d/case.yaml"; done
: > "$c/existing/brownfield"
: > "$c/adopt/brownfield"
for want in "greenfield||ci plain" "brownfield||adopt existing" "all||adopt ci existing plain" \
  "greenfield|existing|existing" "brownfield|a*|adopt" "greenfield|a*|"; do
  set_=${want%%|*} rest=${want#*|} glob=${rest%%|*} expect=${rest#*|}
  got=$(EVAL_SET=$set_ EVAL_CASE=${glob:-*} sh "$here/eval-cases.sh" "$c" | tr '\n' ' ' | sed 's/ $//')
  if [ "$got" = "$expect" ]; then
    pass "eval_cases_${set_}_${glob:-all}"
  else
    fail "eval_cases_${set_}_${glob:-all}" "got '$got', want '$expect'"
  fi
done
status=0
err=$(EVAL_SET=green sh "$here/eval-cases.sh" "$c" 2>&1) || status=$?
if [ "$status" -ne 0 ] && printf '%s' "$err" | grep -q "not 'green'"; then
  pass eval_cases_refuses_unknown_set
else
  fail eval_cases_refuses_unknown_set "status $status: $err"
fi

# result.json records the judge: null with --no-judge, else the one every run
# used. For the second, a folder holding only the fake claude judge comes
# first on PATH; the agent is codex.
o="$work/agent_judge_none/out"
run_agent codex "$o" EVAL_CASE=existing-repo
if [ "$(jq -c .judge "$o/result.json" 2>/dev/null)" = null ]; then
  pass agent_result_records_no_judge
else
  fail agent_result_records_no_judge "status $status: $stdout"
fi
run_agent nobody "$work/agent_nobody"
if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q 'no adapter scripts/agents/nobody.sh'; then
  pass agent_refuses_unknown_adapter
else
  fail agent_refuses_unknown_adapter "status $status: $stdout"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
