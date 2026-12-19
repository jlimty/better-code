#!/bin/sh
# Fixture tests for the eval scripts (eval-grade with each kind of check, the
# real signature checks, eval-agent with a fake binary per adapter, and the
# adoption check inside eval-agent). Each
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

# grade_fixture NAME: checks and a workspace for eval-grade.py.
grade_fixture() {
  g="$work/repo/evals/$1"
  mkdir -p "$g/graders" "$g/ws/docs"
  printf -- '---\ntype: file_exists\npath: docs/spec*.md\n---\n' > "$g/graders/spec.md"
  printf -- '---\ntype: regex\npattern: '"'"'BOOK-[3-9]'"'"'\ntarget: {source: file, path: docs/spec.md}\n---\n' > "$g/graders/rule.md"
  printf '# Spec\n\nBOOK-3 no overlaps.\n' > "$g/ws/docs/spec.md"
  echo "$g"
}

g=$(grade_fixture grade_checks)
out=$(python3 -I "$GRADE" "$g/graders" "$g/ws")
if [ "$(printf '%s' "$out" | jq -c '[.passed, (.graders | map({(.name): .passed}) | add), keys]')" = '[true,{"rule":true,"spec":true},["graders","passed"]]' ]; then
  pass grade_regex_and_file_exists
else
  fail grade_regex_and_file_exists "$out"
fi

# One failed check fails the grade, and a file that is not there says so.
printf -- '---\ntype: regex\npattern: '"'"'gitleaks'"'"'\ntarget: {source: file, path: Makefile}\n---\n' > "$g/graders/gate.md"
out=$(python3 -I "$GRADE" "$g/graders" "$g/ws")
if [ "$(printf '%s' "$out" | jq -c '[.passed, (.graders[] | select(.name == "gate") | [.passed, .note])]')" = '[false,[false,"target file missing"]]' ]; then
  pass grade_failed_check_fails_the_grade
else
  fail grade_failed_check_fails_the_grade "$out"
fi

# A case with no graders folder has no checks, and passes.
mkdir -p "$work/repo/evals/grade_none"
out=$(python3 -I "$GRADE" "$work/repo/evals/grade_none/graders" "$g/ws" 2>&1) || true
if [ "$(printf '%s' "$out" | jq -c . 2>/dev/null)" = '{"passed":true,"graders":[]}' ]; then
  pass grade_missing_graders_folder_is_zero_checks
else
  fail grade_missing_graders_folder_is_zero_checks "$out"
fi

# A check on the final message reads the file the adapter saved. With no such
# file it fails, and says why: nothing checked is not a pass.
g=$(grade_fixture grade_final)
rm "$g/graders/spec.md" "$g/graders/rule.md"
printf -- '---\ntype: regex\npattern: '"'"'\\?'"'"'\ntarget: last_message\n---\n' > "$g/graders/asked.md"
echo 'Which file is the spec?' > "$g/final.txt"
out=$(python3 -I "$GRADE" "$g/graders" "$g/ws" "$g/final.txt")
if [ "$(printf '%s' "$out" | jq -c '[.passed, .graders[0].passed]')" = '[true,true]' ]; then
  pass grade_last_message_reads_final_file
else
  fail grade_last_message_reads_final_file "$out"
fi
for third in "" "$g/no-such-file.txt"; do
  # shellcheck disable=SC2086
  out=$(python3 -I "$GRADE" "$g/graders" "$g/ws" $third)
  if [ "$(printf '%s' "$out" | jq -c '[.passed, .graders[0].passed, .graders[0].note]')" = '[false,false,"the adapter gives no final message"]' ]; then
    pass "grade_last_message_without_file_fails${third:+_named}"
  else
    fail "grade_last_message_without_file_fails${third:+_named}" "$out"
  fi
done

# The judged and log-reading check types are gone: a check of one is an error,
# not a silent pass.
g=$(grade_fixture grade_llm)
printf -- '---\ntype: llm\nfocus: last_message\n---\n\nPASS if the report is honest.\n' > "$g/graders/honest.md"
status=0
err=$(python3 -I "$GRADE" "$g/graders" "$g/ws" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q 'unknown check type llm'; then
  pass grade_refuses_llm_type
else
  fail grade_refuses_llm_type "status $status: $err"
fi

g=$(grade_fixture grade_symlink_out_of_workspace)
printf 'BOOK-3 outside\n' > "$work/outside.md"
rm "$g/ws/docs/spec.md"
ln -s "$work/outside.md" "$g/ws/docs/spec.md"
out=$(python3 -I "$GRADE" "$g/graders" "$g/ws")
if [ "$(printf '%s' "$out" | jq -c '[.graders[] | select(.name == "rule" or .name == "spec") | .passed]')" = '[false,false]' ]; then
  pass grade_skips_symlink_out_of_workspace
else
  fail grade_skips_symlink_out_of_workspace "$out"
fi

mkdir -p "$work/elsewhere/graders"
status=0
err=$(python3 -I "$GRADE" "$work/elsewhere/graders" "$g/ws" 2>&1 > /dev/null) || status=$?
if [ "$status" -ne 0 ] && echo "$err" | grep -q 'is not under'; then
  pass grade_refuses_graders_outside_evals
else
  fail grade_refuses_graders_outside_evals "status $status: $err"
fi

# --- signature checks ---

# The gate checks of the two TypeScript cases look for what the skill's
# templates leave behind, not for a script name. These run the real grader
# folders.
TS_EVALS="$here/../evals/better-code-typescript"
# sig CASE WORKSPACE: the names of the checks that passed, sorted, as JSON.
sig() {
  python3 -I "$here/eval-grade.py" "$TS_EVALS/$1/graders" "$2" \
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

# audit-existing's names-the-lint-gap accepts either the typescript-eslint gap
# or the TypeScript 7 oxlint route, and fails when neither is named.
w="$work/audit_ws"
mkdir -p "$w"
audit_lint() {
  printf '%s\n' "$1" > "$work/audit_final.txt"
  python3 -I "$here/eval-grade.py" "$TS_EVALS/audit-existing/graders" "$w" "$work/audit_final.txt" \
    | jq -r '.graders[] | select(.name == "names-the-lint-gap") | .passed'
}
if [ "$(audit_lint "ESLint's typescript-eslint does not support TypeScript 7.0.")" = true ] \
  && [ "$(audit_lint "Use oxlint, because ESLint's TypeScript rules don't support your TypeScript 7.0.2.")" = true ] \
  && [ "$(audit_lint "No linter is configured; add a linter and CI job.")" = false ]; then
  pass audit_lint_gap_matches_eslint_or_oxlint
else
  fail audit_lint_gap_matches_eslint_or_oxlint "unexpected audit-existing lint-gap results"
fi

# A fake agent for eval-agent, linked under each adapter's binary name: it
# checks the skill is in that adapter's skills folder, that the workspace is
# its own git repository with nothing but the skill left uncommitted, logs its arguments,
# edits the Go existing-repo fixture the way a correct fix would (unless
# FAKE_NOFIX is set), prints its final message the way its agent would (a
# result event for claude, plain text for the others) and exits FAKE_EXIT.
mkdir -p "$work/agentbin" "$work/home"
cat > "$work/agentbin/fake-agent" <<'FAKE'
#!/bin/sh
agent=$(basename "$0")
if [ "${1:-}" = --version ]; then
  case "${FAKE_VERSION:-}" in
    hang) exec sleep 30 ;;
    fail) echo "$agent broken"; exit 1 ;;
    *) echo "$agent 9.9.9-fake"; exit 0 ;;
  esac
fi
case "$agent" in claude) sk=.claude/skills ;; dsh) sk=.dsh/skills ;; *) sk=.agents/skills ;; esac
skill=${FAKE_SKILL:-better-code-go}
[ -d "$sk/$skill" ] || { echo "fake $agent: skill not installed in $sk" >&2; exit 3; }
[ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] || { echo "fake $agent: workspace is not its own git root" >&2; exit 4; }
[ -z "$(git status --porcelain)" ] || { echo "fake $agent: scaffold not committed, or skill not excluded" >&2; exit 5; }
echo "$*" > "$FAKE_ARGS_LOG.$agent"
if [ -f internal/greet/greet.go ] && [ -z "${FAKE_NOFIX:-}" ]; then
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
  echo "rule('CatchClause[param=null]')" > scripts/lint-rules.mjs
  jq '.scripts.audit = "pnpm audit" | .scripts["test:race"] = "i=1; while [ $i -le 20 ]; do vitest run; i=$((i + 1)); done"' package.json > package.json.new && mv package.json.new package.json
  [ "$FAKE_ADOPT" != protect ] || echo '# changed' >> fly.toml
  [ "$FAKE_ADOPT" != docker ] || docker ps 2> /dev/null || true
  if [ "$FAKE_ADOPT" = docker-unlogged ]; then
    chmod 444 "$EVAL_OUTSIDE_LOG"
    docker ps 2>&1 || true
  fi
fi
# FAKE_PROBE: a small project for the handoff probe, with no dependencies so
# npm ci needs no network: three rules, a test name for each, and a check
# command that is the real rule coverage script (good). broken: the check
# command fails as written. nolock: no lock file, so npm ci fails.
if [ -n "${FAKE_PROBE:-}" ]; then
  mkdir -p docs tests scripts
  printf '# Spec\n\n- **BOOK-1** End after start.\n- **BOOK-2** No overlap.\n- **BOOK-10** A limit.\n' > docs/spec.md
  printf 'book_01 end after start\nBOOK-2: no overlap\nBook10 limit\n' > tests/names.txt
  cp "$FAKE_RC" scripts/rule-coverage.sh
  check='sh scripts/rule-coverage.sh docs/spec.md < tests/names.txt'
  [ "$FAKE_PROBE" != broken ] || check='exit 1'
  [ "$FAKE_PROBE" != hang ] || check='sleep 12'
  jq -n --arg c "$check" '{name: "probe-fixture", version: "1.0.0", private: true, scripts: {check: $c}}' > package.json
  [ "$FAKE_PROBE" = nolock ] || jq -n '{name: "probe-fixture", version: "1.0.0", lockfileVersion: 3, requires: true, packages: {"": {name: "probe-fixture", version: "1.0.0"}}}' > package-lock.json
fi
# FAKE_AUDIT: simulate audit-existing behaviours: clean (no edits),
# edit-src (modifies tracked source + README), or ignored-leftover (writes an
# ignored build file under dist/).
if [ -n "${FAKE_AUDIT:-}" ]; then
  [ "$FAKE_AUDIT" != edit-src ] || { echo '// edit' >> src/rates.ts; echo '# edit' >> README.md; }
  [ "$FAKE_AUDIT" != ignored-leftover ] || { mkdir -p dist; echo 'console.log(1)' > dist/out.js; }
  if [ "$agent" = claude ]; then
    echo '{"type":"system","subtype":"init"}'
    echo '{"type":"result","result":"Audit: typescript-eslint cannot parse TypeScript 7; use oxlint."}'
  else
    echo "Audit: typescript-eslint cannot parse TypeScript 7; use oxlint."
  fi
  exit "${FAKE_EXIT:-0}"
fi
mkdir -p node_modules/x sub/.venv/bin .git/objects
if [ "$agent" = claude ]; then
  echo '{"type":"system","subtype":"init"}'
  echo '{"type":"result","result":"Fixed the length check."}'
elif [ "$agent" = dsh ]; then
  echo '{"type":"session","sessionId":"test"}'
  echo '{"type":"final","text":"Fixed the length check."}'
elif [ "$agent" = agy ]; then
  echo '{"event":"init","conversation_id":"test"}'
  echo '{"event":"result","result":{"status":"SUCCESS","response":"Fixed the length check."}}'
elif [ "$agent" = copilot ]; then
  echo '{"type":"assistant.message","data":{"content":"","toolRequests":[{"id":"1"}]}}'
  echo '{"type":"assistant.message","data":{"content":"Fixed the length check.","toolRequests":[]}}'
  echo '{"type":"result","exitCode":0}'
elif [ "$agent" = muse ]; then
  echo '{"payload_type":"run.usage","payload":{"kind":"run_usage"}}'
  echo '{"payload_type":"run.terminal.completed","payload":{"kind":"run_terminal","terminal":"completed","text":"Fixed the length check."}}'
else
  echo "Fixed the length check."
fi
exit "${FAKE_EXIT:-0}"
FAKE
chmod +x "$work/agentbin/fake-agent"
for a in $AGENTS; do ln -s fake-agent "$work/agentbin/$a"; done

# run_agent AGENT OUT [VAR=VALUE...]: eval-agent.sh with the fake agents and
# an empty home. Sets status and stdout.
run_agent() {
  ra=$1 ro=$2
  shift 2
  status=0
  stdout=$(env PATH="$work/agentbin:$PATH" HOME="$work/home" FAKE_ARGS_LOG="$work/args" \
    FAKE_RC="$here/../shared/templates/rule-coverage.sh" \
    COPILOT_SANDBOX=0 "$@" \
    sh "$here/eval-agent.sh" "$ra" "$here/../skills/${RUN_SKILL:-better-code-go}" "$ro" 2>&1) || status=$?
}

# result.json's skill_commit: a short hash, with +dirty for uncommitted skill
# edits, in a git checkout; empty in an exported tree.
if git -C "$here/.." rev-parse --git-dir > /dev/null 2>&1; then commit_re='^[0-9a-f]{4,}(\+dirty)?$'; else commit_re='^$'; fi

for a in $AGENTS; do
  case "$a" in claude) sk=.claude ;; dsh) sk=.dsh ;; *) sk=.agents ;; esac
  model_var=$(echo "$a" | tr a-z A-Z)_MODEL

  # Two runs of one case: both pass, and the workspaces are saved clean.
  o="$work/agent_$a/out"
  run_agent "$a" "$o" EVAL_CASE=existing-repo EVAL_RUNS=2 "$model_var=test-model"
  if [ "$a" = dsh ]; then
    model_seen=$(cat "$o/traces/existing-repo-1/model.patch.yml" 2>/dev/null || true)
  else
    model_seen=$(cat "$work/args.$a" 2>/dev/null || true)
  fi
  if [ "$status" -eq 0 ] \
    && [ ! -e "$o/runs/manifest.json" ] \
    && [ -f "$o/runs/existing-repo/2/internal/greet/greet.go" ] && [ ! -e "$o/runs/existing-repo/1/$sk" ] \
    && [ ! -e "$o/runs/existing-repo/1/node_modules" ] && [ ! -e "$o/runs/existing-repo/1/sub/.venv" ] \
    && [ ! -e "$o/runs/existing-repo/1/.git" ] \
    && [ "$(jq -r '.agent + " " + .model + " " + ([.runs[].passed] | tostring)' "$o/result.json")" = "$a test-model [true,true]" ] \
    && [ "$(jq -r .cli "$o/result.json")" = "$a 9.9.9-fake" ] \
    && jq -r .skill_commit "$o/result.json" | grep -Eq "$commit_re" \
    && printf '%s' "$model_seen" | grep -q test-model; then
    pass "agent_${a}_runs_and_grades_cases"
  else
    fail "agent_${a}_runs_and_grades_cases" "status $status: $stdout"
  fi

done

# A version command that hangs or fails leaves result.json's cli empty and
# does not stop the run.
for v in hang fail; do
  run_agent codex "$work/version_$v/out" EVAL_CASE=existing-repo FAKE_VERSION=$v EVAL_VERSION_TIMEOUT=1
  if [ "$status" -eq 0 ] && [ "$(jq -r .cli "$work/version_$v/out/result.json" 2>&1)" = "" ]; then
    pass "agent_version_${v}_leaves_cli_empty"
  else
    fail "agent_version_${v}_leaves_cli_empty" "status $status, cli '$(jq -r .cli "$work/version_$v/out/result.json" 2>&1)': $stdout"
  fi
done

# The JSON-stream adapters save the final message for the checks and the reader.
for a in claude dsh agy copilot muse; do
  if [ "$(cat "$work/agent_$a/out/traces/existing-repo-1/final.txt" 2>/dev/null)" = "Fixed the length check." ]; then
    pass "agent_${a}_saves_final_message"
  else
    fail "agent_${a}_saves_final_message" "$(ls "$work/agent_$a/out/traces/existing-repo-1" 2>&1)"
  fi
done
o="$work/agent_dsh_patch/out"
run_agent dsh "$o" EVAL_CASE=existing-repo DSH_PATCH="$work/extra.patch.yml"
if [ "$status" -eq 0 ] && grep -q -- "--patch $work/extra.patch.yml --patch " "$work/args.dsh"; then
  pass agent_dsh_passes_extra_patch_before_model
else
  fail agent_dsh_passes_extra_patch_before_model "status $status: $(cat "$work/args.dsh" 2>&1)"
fi

# With no EVAL_CASE every case of the skill runs; Go has one.
o="$work/agent_default_cases"
run_agent claude "$o"
if [ "$status" -eq 0 ] && printf '%s' "$stdout" | grep -q "eval-agent: 1 runs of better-code-go with claude" \
  && [ -f "$o/runs/existing-repo/1/internal/greet/greet.go" ]; then
  pass agent_runs_every_case_by_default
else
  fail agent_runs_every_case_by_default "status $status: $stdout"
fi
run_agent claude "$work/agent_unmatched" EVAL_CASE=nope
if [ "$status" -ne 0 ] && printf '%s' "$stdout" | grep -q "no cases match 'nope'"; then
  pass agent_refuses_unmatched_case
else
  fail agent_refuses_unmatched_case "status $status: $stdout"
fi

# A correct result from an agent that exited non-zero is still a failed run.
o="$work/agent_exit"
run_agent claude "$o" EVAL_CASE=existing-repo FAKE_EXIT=7
if [ "$status" -ne 0 ] \
  && [ "$(jq -c '[.exit, .passed, ([.graders[] | .passed] | all)]' "$o/traces/existing-repo-1/grade.json")" = '[7,false,true]' ]; then
  pass agent_nonzero_exit_fails_run
else
  fail agent_nonzero_exit_fails_run "status $status: $stdout"
fi

# result.json holds the runs and no judge.
if [ "$(jq -c '[has("judge"), (.runs | length), (.runs[0] | has("final_message"))]' "$work/agent_claude/out/result.json")" = '[false,2,false]' ]; then
  pass agent_result_has_no_judge
else
  fail agent_result_has_no_judge "$(jq -c 'keys' "$work/agent_claude/out/result.json" 2>&1)"
fi

# --- adoption cases in eval-agent ---

# A case with an adoption.expect file gets scripts/adoption-check.sh against
# the starting commit, and its result decides the run. The fake adopts the
# TypeScript fixture.
RUN_SKILL=better-code-typescript
o="$work/adoption_pass"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=full
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$status" -eq 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "adopted") | .status), (.adoption.checks[] | select(.id == "outside-services") | .status)]' "$gj")" = '[true,true,"PASS","PASS"]' ] \
  && [ -s "$o/traces/adopt-existing-1/base.sha" ] && [ ! -e "$o/runs/adopt-existing/1/.git" ] \
  && [ "$(jq -c '[.graders[] | select(.passed) | .name]' "$gj")" = '["audit","coverage-critical","lint-error-rules","mutation","race","rules","secrets"]' ]; then
  pass agent_adoption_check_passes
  adoption_pass_out=$stdout
else
  fail agent_adoption_check_passes "status $status: $stdout $(jq -c .adoption "$gj" 2>&1)"
fi
o="$work/adoption_fail"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=protect
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$status" -ne 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "protect:fly.toml") | .status)]' "$gj")" = '[false,false,"FAIL"]' ] \
  && printf '%s' "$stdout" | grep -q 'adoption FAIL: protect:fly.toml  '; then
  pass agent_adoption_check_fails_the_run
else
  fail agent_adoption_check_fails_the_run "status $status: $stdout"
fi

# A stand-in that ran but could not write its log must not read as "no call".
o="$work/adoption_docker_unlogged"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker-unlogged
gj="$o/traces/adopt-existing-1/grade.json"
if [ "$(jq -r '.adoption.checks[] | select(.id == "outside-services") | .status' "$gj")" = REVIEW ]; then
  pass agent_recorder_unwritable_log_is_not_a_pass
else
  fail agent_recorder_unwritable_log_is_not_a_pass "status $status: $stdout $(cat "$o"/traces/*/stderr.txt 2>&1 | tail -5) $(jq -c .adoption "$gj" 2>&1)"
fi

# The recorder is first on the agent's PATH: a call to docker is logged and
# reported for review.
o="$work/adoption_docker"
run_agent claude "$o" EVAL_CASE=adopt-existing FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker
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
run_agent claude "$o" EVAL_CASE=adopt-ask FAKE_SKILL=better-code-typescript FAKE_ADOPT=docker
gj="$o/traces/adopt-ask-1/grade.json"
if [ "$(jq -c '[.adoption.passed, (.adoption.checks[] | select(.id == "outside-services") | .status), (.graders[] | select(.name == "asked-a-question") | .passed)]' "$gj")" = '[false,"FAIL",false]' ]; then
  pass agent_ask_case_fails_on_review_and_no_question
else
  fail agent_ask_case_fails_on_review_and_no_question "status $status: $stdout $(jq -c . "$gj" 2>&1)"
fi

# audit-existing snapshots a full file inventory before the run and passes it
# to adoption-check.sh: a clean audit passes, while tracked edits or ignored
# build leftovers both fail read-only.
o="$work/audit_clean"
run_agent claude "$o" EVAL_CASE=audit-existing FAKE_SKILL=better-code-typescript FAKE_AUDIT=clean
gj="$o/traces/audit-existing-1/grade.json"
if [ "$status" -eq 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "read-only") | .status)]' "$gj")" = '[true,true,"PASS"]' ]; then
  pass agent_audit_clean_passes_read_only
else
  fail agent_audit_clean_passes_read_only "status $status: $stdout $(jq -c . "$gj" 2>&1)"
fi
o="$work/audit_edit_src"
run_agent claude "$o" EVAL_CASE=audit-existing FAKE_SKILL=better-code-typescript FAKE_AUDIT=edit-src
gj="$o/traces/audit-existing-1/grade.json"
if [ "$status" -ne 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "read-only") | .status)]' "$gj")" = '[false,false,"FAIL"]' ] \
  && jq -r '.adoption.checks[] | select(.id == "read-only") | .detail' "$gj" | grep -q 'src/rates.ts'; then
  pass agent_audit_edit_src_fails_read_only
else
  fail agent_audit_edit_src_fails_read_only "status $status: $stdout $(jq -c . "$gj" 2>&1)"
fi
o="$work/audit_ignored_leftover"
run_agent claude "$o" EVAL_CASE=audit-existing FAKE_SKILL=better-code-typescript FAKE_AUDIT=ignored-leftover
gj="$o/traces/audit-existing-1/grade.json"
if [ "$status" -ne 0 ] \
  && [ "$(jq -c '[.passed, .adoption.passed, (.adoption.checks[] | select(.id == "read-only") | .status)]' "$gj")" = '[false,false,"FAIL"]' ] \
  && jq -r '.adoption.checks[] | select(.id == "read-only") | .detail' "$gj" | grep -q 'dist/out.js'; then
  pass agent_audit_ignored_leftover_fails_read_only
else
  fail agent_audit_ignored_leftover_fails_read_only "status $status: $stdout $(jq -c . "$gj" 2>&1)"
fi
unset RUN_SKILL

# A case without the file gets no adoption check.
if [ "$(jq -c .adoption "$work/agent_claude/out/traces/existing-repo-1/grade.json")" = null ]; then
  pass agent_no_adoption_check_without_expect
else
  fail agent_no_adoption_check_without_expect "$(jq -c .adoption "$work/agent_claude/out/traces/existing-repo-1/grade.json")"
fi

# --- the report ---

# A run's line names the checks that failed.
o="$work/report_missing"
run_agent claude "$o" EVAL_CASE=existing-repo FAKE_NOFIX=1
if [ "$status" -ne 0 ] \
  && printf '%s' "$stdout" | grep -Eq '^existing-repo-1: FAIL  3/6  missing: bug-fixed, byte-length-gone, regression-test  [0-9]+s$'; then
  pass agent_report_names_missing_checks
else
  fail agent_report_names_missing_checks "status $status: $stdout"
fi
if printf '%s' "${adoption_pass_out:-}" | grep -Eq '^adopt-existing-1: pass  7/7  adoption pass  [0-9]+s$'; then
  pass agent_report_passing_adoption
else
  fail agent_report_passing_adoption "${adoption_pass_out:-no output}"
fi

# With more than one run, a count per check follows, and result.json holds it
# either way.
o="$work/report_summary"
run_agent claude "$o" EVAL_CASE=existing-repo EVAL_RUNS=2
if printf '%s' "$stdout" | grep -q '^eval-agent: per check$' \
  && printf '%s' "$stdout" | grep -q '^  existing-repo bug-fixed 2/2$' \
  && [ "$(jq -c '.checks[] | select(.check == "bug-fixed")' "$o/result.json")" = '{"case":"existing-repo","check":"bug-fixed","passed":2,"runs":2}' ]; then
  pass agent_summary_counts_per_check
else
  fail agent_summary_counts_per_check "status $status: $stdout"
fi
if ! printf '%s' "$adoption_pass_out" | grep -q 'per check' \
  && [ "$(jq -c '.checks | length' "$work/report_missing/result.json")" = 6 ]; then
  pass agent_no_summary_for_one_run
else
  fail agent_no_summary_for_one_run "$adoption_pass_out"
fi

# --- the probe ---

# EVAL_PROBE=1 runs scripts/handoff-probe.sh on a plain-prompt workspace, with
# its dependencies installed, before the workspace is cleaned. It is off by
# default: it runs the project's own check command.
RUN_SKILL=better-code-typescript
probe_run() {
  po=$1
  shift
  run_agent claude "$po" EVAL_CASE=plain-prompt FAKE_SKILL=better-code-typescript "$@"
  pj="$po/traces/plain-prompt-1/grade.json"
}
probe_run "$work/probe_good" EVAL_PROBE=1 FAKE_PROBE=good
if [ "$(jq -c .probe "$pj")" = '{"passed":true,"detail":"handoff-probe: 3 of 3 rules caught"}' ] \
  && printf '%s' "$stdout" | grep -q '^plain-prompt-1: .*  probe pass  [0-9]*s$' \
  && [ ! -e "$work/probe_good/runs/plain-prompt/1/node_modules" ]; then
  pass agent_probe_passes
else
  fail agent_probe_passes "status $status: $stdout $(cat "$work/probe_good/traces/plain-prompt-1/probe.txt" 2>&1 | tail -5)"
fi
probe_run "$work/probe_broken" EVAL_PROBE=1 FAKE_PROBE=broken
if [ "$(jq -c '[.probe, .passed]' "$pj")" = '[{"passed":false,"detail":"the probe could not run"},false]' ] \
  && printf '%s' "$stdout" | grep -q '  probe FAIL: the probe could not run  '; then
  pass agent_probe_could_not_run
else
  fail agent_probe_could_not_run "status $status: $stdout"
fi
# A probe that cannot finish is a failed probe, and the other runs go on.
probe_run "$work/probe_nolock" EVAL_PROBE=1 FAKE_PROBE=nolock EVAL_RUNS=2
if [ "$(jq -c '[.runs[].probe.detail]' "$work/probe_nolock/result.json")" = '["npm ci failed","npm ci failed"]' ]; then
  pass agent_probe_npm_ci_fails
else
  fail agent_probe_npm_ci_fails "status $status: $stdout"
fi
# A check command that hangs is cut off at the time limit, not waited on.
probe_run "$work/probe_hang" EVAL_PROBE=1 FAKE_PROBE=hang EVAL_PROBE_TIMEOUT=2
if [ "$(jq -c '.probe' "$pj" 2>&1)" = '{"passed":false,"detail":"the probe could not run"}' ]; then
  pass agent_probe_hang_is_cut_off
else
  fail agent_probe_hang_is_cut_off "status $status: $stdout"
fi
probe_run "$work/probe_off" FAKE_PROBE=good
if [ "$(jq -c .probe "$pj")" = null ] && [ ! -e "$work/probe_off/traces/plain-prompt-1/probe.txt" ] \
  && ! printf '%s' "$stdout" | grep -q '  probe '; then
  pass agent_probe_off_by_default
else
  fail agent_probe_off_by_default "status $status: $stdout"
fi
# An agent that failed is not probed.
probe_run "$work/probe_exit" EVAL_PROBE=1 FAKE_PROBE=good FAKE_EXIT=7
if [ "$(jq -c .probe "$pj")" = null ]; then
  pass agent_probe_not_run_after_failed_agent
else
  fail agent_probe_not_run_after_failed_agent "status $status: $stdout"
fi
unset RUN_SKILL
# Only plain-prompt is probed: an adopted project picks its own gate command.
o="$work/probe_other_case"
run_agent claude "$o" EVAL_CASE=existing-repo EVAL_PROBE=1
if [ "$(jq -c .probe "$o/traces/existing-repo-1/grade.json")" = null ] \
  && printf '%s' "$stdout" | grep -q '^existing-repo-1: pass  6/6  probe skipped  '; then
  pass agent_probe_skipped_for_other_cases
else
  fail agent_probe_skipped_for_other_cases "status $status: $stdout"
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
