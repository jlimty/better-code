#!/bin/sh
# Tests for skills/better-code-typescript/templates/rules.sh,
# audit-signatures.sh, check.sh and needs-env.sh (secrets.sh has its own
# suite, test-secrets.sh). Each
# case runs the shipped wrapper in a fresh directory and prints PASS or FAIL;
# exits 1 if any case failed.
#
#   - rules.sh runs with a Vitest double at node_modules/.bin/vitest that
#     prints noise to stdout, writes $VITEST_JSON (printf format) to the
#     --json=FILE it is given, and exits $VITEST_STATUS. The real
#     rule-coverage.sh reads the names.
#   - audit-signatures.sh runs with an `npm` double on PATH that records each
#     call and prints npm's output for a verified run, a missing key
#     (EMISSINGSIGNATUREKEY), an invalid signature, an expired key or a
#     network error, in the order given. No registry is contacted.
#   - check.sh runs with npm, pnpm, yarn and bun doubles on PATH that record
#     each call and pass, fail or print a "not run" line by the gate's name.
#   - needs-env.sh runs for real, with the environment and a .env file set per
#     case; the command it guards writes a marker file. Two cases run it under
#     check.sh through the real npm.
# Needs node, git and npm; a missing one fails. Run from anywhere:
#   sh scripts/test-typescript-gates.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
T=$root/skills/better-code-typescript/templates
work=$(mktemp -d "${TMPDIR:-/tmp}/test-typescript-gates.XXXXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in node git; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-typescript-gates: $tool not found" >&2; exit 1; }
done

# expect CASE STATUS SUBSTRING...: the last run exited STATUS and its output
# has every SUBSTRING.
expect() {
  c=$1
  want=$2
  shift 2
  if [ "$status" -ne "$want" ]; then
    fail "$c" "exit $status, want $want; output: $out"
    return
  fi
  for s in "$@"; do
    case $out in
      *"$s"*) ;;
      *) fail "$c" "output lacks '$s': $out"; return ;;
    esac
  done
  pass "$c"
}

# --- rules.sh ---

# rules NAME STATUS JSON: runs rules.sh in a fresh project whose spec has
# BOOK-1, with the Vitest double exiting STATUS after writing JSON.
rules() {
  d=$work/rules-$1
  mkdir -p "$d/scripts" "$d/docs" "$d/node_modules/.bin"
  cp "$T/rules.sh" "$T/rule-coverage.sh" "$d/scripts/"
  printf -- "${RULES_SPEC:-- **BOOK-1** a rule\\n}" > "$d/docs/spec.md"
  cat > "$d/node_modules/.bin/vitest" <<'SH'
#!/bin/sh
# Vitest double: `vitest list [-c CONFIG] --json=FILE`. A config other than
# vitest.config.ts lists VITEST_JSON2 and exits VITEST_STATUS2.
[ "$1" = list ] || { echo "vitest double: expected list, got $*" >&2; exit 97; }
shift
json=$VITEST_JSON
code=$VITEST_STATUS
if [ "$1" = -c ]; then
  [ "$2" = vitest.config.ts ] || { json=$VITEST_JSON2; code=$VITEST_STATUS2; }
  shift 2
fi
case $1 in --json=*) file=${1#--json=} ;; *) echo "vitest double: no --json=FILE" >&2; exit 97 ;; esac
echo "[dotenv] injecting env (0) from .env"
echo "BOOK-1 noise on stdout that is not a test name"
printf '%b' "$json" > "$file"
exit "$code"
SH
  chmod +x "$d/node_modules/.bin/vitest"
  rn=$1
  rs=$2
  rj=$3
  shift 3
  status=0
  out=$(cd "$d" && VITEST_STATUS=$rs VITEST_JSON=$rj VITEST_STATUS2=${VITEST_STATUS2:-0} VITEST_JSON2=${VITEST_JSON2:-[]} sh scripts/rules.sh "$@" 2>&1) || status=$?
}

rules valid_title 0 '[{"name":"bookings > BOOK-1: rejects an overlap","file":"test/a.test.ts"}]'
expect rules_valid_title 0 'rule-coverage: 1 rules, 1 covered'

rules listing_failed 1 '[]'
expect rules_listing_failed 1 'rules: vitest listing failed'

rules malformed_json 0 '[{"name": '
expect rules_malformed_json 1 'rules: vitest listing failed (output is not the expected JSON)'

rules not_an_array 0 '{"name":"BOOK-1"}'
expect rules_not_an_array 1 'not a JSON array' 'output is not the expected JSON'

rules entry_without_name 0 '[{"file":"test/a.test.ts"}]'
expect rules_entry_without_name 1 'an entry has no name' 'output is not the expected JSON'

rules id_only_in_suite_title 0 '[{"name":"BOOK-1 overlaps > rejects an overlap"}]'
expect rules_id_only_in_suite_title 1 'rule-coverage: 1 rules, 0 covered' 'BOOK-1 has no test named after it'

rules no_tests 0 '[]'
expect rules_no_tests 1 'no test names on standard input'

# Rules tested under a second Vitest config: every config named as an argument
# is listed, and the names are added together.
# The spec has one rule tested under each config, so a pass needs both
# listings: reading only the first or only the last leaves a rule uncovered.
RULES_SPEC='- **BOOK-1** a rule\n- **BOOK-2** another rule\n'
plain='[{"name":"bookings > BOOK-2: lists a room"}]'
race='[{"name":"races > BOOK-1: two bookings at once"}]'
# Set as variables, not as a prefix to the call: on a function call a prefix
# assignment can outlive the call.
VITEST_STATUS2=0
VITEST_JSON2=$race
rules second_config_not_named 0 "$plain"
expect rules_second_config_not_named 1 'rule-coverage: 2 rules, 1 covered' 'BOOK-1 has no test named after it'

rules second_config_named 0 "$plain" vitest.config.ts vitest.race.config.ts
expect rules_second_config_named 0 'rule-coverage: 2 rules, 2 covered'

rules only_second_config 0 "$plain" vitest.race.config.ts
expect rules_only_second_config 1 'rule-coverage: 2 rules, 1 covered' 'BOOK-2 has no test named after it'

VITEST_STATUS2=1
rules second_listing_failed 0 "$plain" vitest.config.ts vitest.race.config.ts
expect rules_second_listing_failed 1 'rules: vitest listing failed (vitest.race.config.ts)'

VITEST_STATUS2=0
VITEST_JSON2='{"name":"BOOK-1"}'
rules second_not_an_array 0 "$plain" vitest.config.ts vitest.race.config.ts
expect rules_second_not_an_array 1 'not a JSON array' 'output is not the expected JSON'
unset VITEST_STATUS2 VITEST_JSON2 RULES_SPEC

# Rules in several design notes: passed via --spec (repeatable, space or =)
# or RULE_SPECS, without editing scripts/rules.sh.
rules design_notes 0 '[{"name":"bookings > BOOK-1: rejects an overlap"}]'
expect rules_design_notes_default 0 'rule-coverage: 1 rules, 1 covered'
mkdir -p "$d/docs/design"
printf -- '- **RATE-1** bands\n' > "$d/docs/design/rates.md"
printf -- '- **HOLD-1** one hold\n' > "$d/docs/design/holds.md"
printf -- '- **SPACE-1** spaced path\n' > "$d/docs/design/my rules.md"

status=0
out=$(cd "$d" && VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"}]' sh scripts/rules.sh --spec docs/design/rates.md --spec docs/design/holds.md 2>&1) || status=$?
expect rules_spec_flag_second_uncovered 1 'rule-coverage: 2 rules, 1 covered' 'HOLD-1 has no test named after it'

status=0
out=$(cd "$d" && VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"},{"name":"holds > HOLD-1: one hold"}]' sh scripts/rules.sh --spec docs/design/rates.md --spec=docs/design/holds.md 2>&1) || status=$?
expect rules_spec_flag_covered 0 'rule-coverage: 2 rules, 2 covered'

# --spec handles a path with a space in it.
status=0
out=$(cd "$d" && VITEST_STATUS=0 VITEST_JSON='[{"name":"spaces > SPACE-1: works"}]' sh scripts/rules.sh --spec "docs/design/my rules.md" 2>&1) || status=$?
expect rules_spec_flag_with_space 0 'rule-coverage: 1 rules, 1 covered'

# --spec combines cleanly with multiple Vitest configs (in either order).
status=0
out=$(cd "$d" && VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"}]' VITEST_STATUS2=0 VITEST_JSON2='[{"name":"holds > HOLD-1: one hold"}]' \
  sh scripts/rules.sh --spec docs/design/rates.md vitest.config.ts --spec docs/design/holds.md vitest.race.config.ts 2>&1) || status=$?
expect rules_spec_flag_with_configs 0 'rule-coverage: 2 rules, 2 covered'

# -- stops option parsing; remaining args are Vitest configs.
status=0
out=$(cd "$d" && VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"}]' VITEST_STATUS2=0 VITEST_JSON2='[{"name":"holds > HOLD-1: one hold"}]' \
  sh scripts/rules.sh --spec docs/design/rates.md --spec docs/design/holds.md -- vitest.config.ts vitest.race.config.ts 2>&1) || status=$?
expect rules_double_dash_configs 0 'rule-coverage: 2 rules, 2 covered'

# RULE_SPECS passes space-separated spec files without globbing.
status=0
out=$(cd "$d" && RULE_SPECS='docs/design/rates.md docs/design/holds.md' VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"}]' sh scripts/rules.sh 2>&1) || status=$?
expect rules_env_second_uncovered 1 'rule-coverage: 2 rules, 1 covered' 'HOLD-1 has no test named after it'

status=0
out=$(cd "$d" && RULE_SPECS='docs/design/rates.md docs/design/holds.md' VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"},{"name":"holds > HOLD-1: one hold"}]' sh scripts/rules.sh 2>&1) || status=$?
expect rules_env_covered 0 'rule-coverage: 2 rules, 2 covered'

status=0
out=$(cd "$d" && RULE_SPECS='docs/design/*.md' VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"},{"name":"holds > HOLD-1: one hold"}]' sh scripts/rules.sh 2>&1) || status=$?
expect rules_env_no_glob 1 'rule-coverage: no such file: docs/design/*.md'

# --spec overrides RULE_SPECS when both are given.
status=0
out=$(cd "$d" && RULE_SPECS='docs/design/holds.md' VITEST_STATUS=0 VITEST_JSON='[{"name":"rates > RATE-1: bands"}]' sh scripts/rules.sh --spec docs/design/rates.md 2>&1) || status=$?
expect rules_spec_flag_beats_env 0 'rule-coverage: 1 rules, 1 covered'

# Bad options and empty spec arguments fail with exit 2 before running Vitest.
status=0
out=$(cd "$d" && VITEST_STATUS=99 VITEST_JSON='[]' sh scripts/rules.sh --spec 2>&1) || status=$?
expect rules_spec_missing_value 2 'rules: --spec needs a file path'

status=0
out=$(cd "$d" && VITEST_STATUS=99 VITEST_JSON='[]' sh scripts/rules.sh --spec= 2>&1) || status=$?
expect rules_spec_empty_equals 2 'rules: --spec needs a file path'

status=0
out=$(cd "$d" && VITEST_STATUS=99 VITEST_JSON='[]' sh scripts/rules.sh --bogus 2>&1) || status=$?
expect rules_unknown_option 2 'rules: unknown option --bogus'

status=0
out=$(cd "$d" && RULE_SPECS='   ' VITEST_STATUS=99 VITEST_JSON='[]' sh scripts/rules.sh 2>&1) || status=$?
expect rules_env_whitespace_only 2 'rules: RULE_SPECS names no spec file'

# --- audit-signatures.sh ---

# An npm double on PATH: each call records its arguments in $NPM_LOG (with
# "fresh-cache" when it was given a --cache folder that is empty or absent),
# then acts as the next word of $NPM_RUNS: pass, missing (npm 10's
# EMISSINGSIGNATUREKEY for a registry signature), attest (npm 10.9.9's for
# attestations, as seen on a hosted runner), missing9 (npm 9's), invalid,
# expired or offline.
# The error lines follow npm's own output (lib/utils/display.js and pacote's
# registry.js in npm 10.9).
mkdir -p "$work/npm-bin"
cat > "$work/npm-bin/npm" <<'SH'
#!/bin/sh
[ "$1 $2" = "audit signatures" ] || { echo "npm double: expected audit signatures, got $*" >&2; exit 97; }
n=$(($(wc -l < "$NPM_LOG") + 1))
note=
if [ "${3:-}" = --cache ]; then
  [ -n "$(ls -A "$4" 2> /dev/null)" ] || note=" fresh-cache"
fi
printf '%s%s\n' "$*" "$note" >> "$NPM_LOG"
run=$(printf '%s\n' $NPM_RUNS | sed -n "${n}p")
key='SHA256:DhQ8wR5APBvFHLF/+Tc+AYvPOdTpcIDqOhxsBHRwC7U'
case $run in
  pass)
    echo "audited 412 packages in 3s"
    echo "412 packages have verified registry signatures" ;;
  missing|missing9)
    p='npm error'; [ "$run" = missing ] || p='npm ERR!'
    echo "$p code EMISSINGSIGNATUREKEY" >&2
    echo "$p @rollup/plugin-json@6.2.0 has a registry signature with keyid: $key but no corresponding public key can be found" >&2
    exit 1 ;;
  attest)
    echo "npm error code EMISSINGSIGNATUREKEY" >&2
    echo "npm error @rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found" >&2
    exit 1 ;;
  invalid)
    echo "audited 412 packages in 3s"
    echo "1 package has an invalid registry signature:"
    echo "left-pad@1.3.0 (https://registry.npmjs.org/)"
    exit 1 ;;
  expired)
    echo "npm error code EEXPIREDSIGNATUREKEY" >&2
    echo "npm error left-pad@1.3.0 has a registry signature with keyid: $key but the corresponding public key has expired 2025-01-29T00:00:00.000Z" >&2
    exit 1 ;;
  offline)
    echo "npm error code ENOTFOUND" >&2
    echo "npm error EMISSINGSIGNATUREKEY is not this error" >&2
    exit 7 ;;
  *) echo "npm double: no run $n in '$NPM_RUNS'" >&2; exit 98 ;;
esac
SH
chmod +x "$work/npm-bin/npm"

# signatures NAME RUNS...: runs audit-signatures.sh in a fresh project with the
# npm double acting out RUNS; sets $status, $out and $log (the npm calls).
signatures() {
  d=$work/sig-$1
  shift
  mkdir -p "$d/scripts"
  cp "$T/audit-signatures.sh" "$d/scripts/audit-signatures.sh"
  : > "$work/npm.log"
  status=0
  out=$(cd "$d" && env PATH="$work/npm-bin:$PATH" NPM_LOG="$work/npm.log" NPM_RUNS="$*" sh scripts/audit-signatures.sh 2>&1) || status=$?
  log=$(cat "$work/npm.log")
}

# calls CASE N: the npm double ran exactly N times.
calls() {
  got=$(printf '%s\n' "$log" | grep -c . || true)
  if [ "$got" -eq "$2" ]; then pass "$1"; else fail "$1" "npm ran $got times, want $2: $log"; fi
}

signatures verified pass
expect signatures_verified 0 '412 packages have verified registry signatures'
calls signatures_verified_runs_once 1

signatures invalid invalid
expect signatures_invalid_fails 1 'invalid registry signature' 'left-pad@1.3.0'
calls signatures_invalid_not_retried 1

signatures expired expired
expect signatures_expired_fails 1 'EEXPIREDSIGNATUREKEY'
calls signatures_expired_not_retried 1

# Other failures keep npm's exit status; the key code in a message line is not
# npm's error code, so it starts no retry.
signatures offline offline
expect signatures_other_error_keeps_status 7 'ENOTFOUND'
calls signatures_other_error_not_retried 1

signatures missing_then_pass missing pass
expect signatures_missing_key_retried 0 '@rollup/plugin-json@6.2.0 has a registry signature' \
  'retrying once with an empty npm cache' '412 packages have verified registry signatures' \
  'the retry (a full npm audit signatures) passed'
calls signatures_missing_key_retried_once 2
case $log in
  "audit signatures"*"audit signatures --cache "*" fresh-cache") pass signatures_retry_uses_empty_cache ;;
  *) fail signatures_retry_uses_empty_cache "npm calls: $log" ;;
esac

signatures attest_then_pass attest pass
expect signatures_attestation_missing_key_retried 0 \
  'npm error code EMISSINGSIGNATUREKEY' \
  'npm error @rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found' \
  'retrying once with an empty npm cache' 'the retry (a full npm audit signatures) passed'
calls signatures_attestation_missing_key_retried_once 2

signatures attest_twice attest attest
expect signatures_attestation_missing_key_twice_fails 1 \
  'has attestations but no corresponding public key(s) can be found' 'failed twice' 'npm/cli#10300'
calls signatures_attestation_missing_key_retried_only_once 2

signatures missing_twice missing missing
expect signatures_missing_key_twice_fails 1 'signature verification failed twice' 'The gate stays failed'
calls signatures_missing_key_retried_only_once 2

signatures missing_then_invalid missing invalid
expect signatures_retry_invalid_fails 1 'invalid registry signature' 'failed twice'

signatures npm9_missing missing9 pass
expect signatures_npm9_missing_key_retried 0 'the retry (a full npm audit signatures) passed'
calls signatures_npm9_missing_key_retried_once 2

# Without npm the gate fails; a missing tool is not a pass.
mkdir -p "$work/no-npm-bin"
for t in mktemp rm cat grep; do ln -s "$(command -v "$t")" "$work/no-npm-bin/$t"; done
status=0
out=$(cd "$work/sig-verified" && PATH="$work/no-npm-bin" /bin/sh scripts/audit-signatures.sh 2>&1) || status=$?
if [ "$status" -ne 0 ]; then pass signatures_missing_npm; else fail signatures_missing_npm "exit 0; output: $out"; fi

# The reference audit script keeps both advisory audits ahead of the
# signature check, which goes through the wrapper.
ref=$root/skills/better-code-typescript/references/typescript.md
want='"audit": "npm audit --omit=dev --audit-level=moderate && npm audit --audit-level=high && sh scripts/audit-signatures.sh"'
if grep -qF "$want" "$ref"; then pass reference_audit_script; else fail reference_audit_script "$ref lacks $want"; fi

# Both fixtures carry the shipped script and run it from their audit script.
for fx in booking ci-service; do
  dir=$root/evals/better-code-typescript/fixtures/$fx
  if cmp -s "$root/skills/better-code-typescript/templates/audit-signatures.sh" "$dir/scripts/audit-signatures.sh" && grep -qF "$want" "$dir/package.json"; then
    pass "fixture_audit_script_$fx"
  else
    fail "fixture_audit_script_$fx" "$dir: scripts/audit-signatures.sh differs from the template, or package.json lacks $want"
  fi
done

# --- check.sh ---

# Package-manager doubles on PATH: each records "<name> <arguments>" in
# $PM_LOG, then acts on the gate's name: ok* passes, bad* prints a finding and
# exits 1, skip writes its name to $CHECK_NOT_RUN as secrets.sh and
# needs-env.sh do and exits 0, says only prints the words "not run", skipfail
# writes to the file and exits 1, lingers leaves a child holding its output
# open for 6 seconds.
mkdir -p "$work/check-bin"
for pm in npm pnpm yarn bun; do
  cat > "$work/check-bin/$pm" <<'SH'
#!/bin/sh
printf '%s %s\n' "${0##*/}" "$*" >> "$PM_LOG"
[ "$1" = run ] || { echo "package manager double: expected run, got $*" >&2; exit 97; }
case $2 in
  ok*) echo "$2 output" ;;
  bad*) echo "$2: boom"; exit 1 ;;
  skip) echo "skip: not run: the database is not running" >&2; echo skip >> "$CHECK_NOT_RUN" ;;
  says) echo "says: not run: but nothing told check so" ;;
  skipfail) echo skipfail >> "$CHECK_NOT_RUN"; exit 1 ;;
  lingers) (sleep 6) & echo "lingers output" ;;
  *) echo "package manager double: unknown gate $2" >&2; exit 97 ;;
esac
SH
  chmod +x "$work/check-bin/$pm"
done

# check NAME AGENT LOCKFILE GATE...: runs check.sh in a fresh project with the
# doubles first on PATH, npm_config_user_agent set to AGENT and an empty
# LOCKFILE (- for none). Sets $status, $out (both streams), $err (stderr
# only) and $calls. Temporary files go to the project's own tmp folder.
check() {
  d=$work/check-$1
  agent=$2
  lock=$3
  shift 3
  mkdir -p "$d/scripts" "$d/tmp"
  cp "$T/check.sh" "$d/scripts/"
  [ "$lock" = - ] || : > "$d/$lock"
  : > "$d/pm.log"
  status=0
  (cd "$d" && PATH="$work/check-bin:$PATH" PM_LOG="$d/pm.log" TMPDIR="$d/tmp" npm_config_user_agent="$agent" \
    sh scripts/check.sh "$@" > "$d/stdout.txt" 2> "$d/stderr.txt") || status=$?
  out=$(cat "$d/stdout.txt" "$d/stderr.txt")
  err=$(cat "$d/stderr.txt")
  calls=$(tr '\n' ';' < "$d/pm.log")
}

# called CASE WANT: the package-manager calls were exactly WANT.
called() {
  if [ "$calls" = "$2" ]; then pass "$1"; else fail "$1" "calls: $calls, want $2"; fi
}

check all_pass '' - ok ok2
expect check_all_pass 0 'check: ok' 'ok output' 'check: ok2' 'ok2 output'
case $out in
  *'check: failed'* | *'check: not run'*) fail check_all_pass_no_summary "a clean run printed a summary: $out" ;;
  *) pass check_all_pass_no_summary ;;
esac
if [ -z "$(ls -A "$d/tmp")" ]; then pass check_leaves_no_temporary_files; else fail check_leaves_no_temporary_files "left: $(ls -A "$d/tmp")"; fi

# A failing gate does not stop the ones after it, and the check still fails.
check later_gates_run '' - bad ok
expect check_later_gates_run 1 'bad: boom' 'ok output' 'check: failed: bad'
called check_later_gates_called 'npm run bad;npm run ok;'
if [ -z "$(ls -A "$d/tmp")" ]; then pass check_failure_leaves_no_temporary_files; else fail check_failure_leaves_no_temporary_files "left: $(ls -A "$d/tmp")"; fi

check every_failure_named '' - bad ok bad2
expect check_every_failure_named 1 'check: failed: bad bad2'

check last_gate_fails '' - ok bad
expect check_last_gate_fails 1 'check: failed: bad'

# A gate that says it was not run is named, and does not fail the check. The
# gate after it is not named with it.
check not_run_named '' - skip ok
expect check_not_run_named 0 'skip: not run: the database is not running'
if [ "$(printf '%s\n' "$err" | grep '^check: not run')" = 'check: not run: skip' ]; then pass check_not_run_names_only_that_gate; else fail check_not_run_names_only_that_gate "stderr: $err"; fi

check not_run_and_failed '' - skip bad
expect check_not_run_and_failed 1 'check: not run: skip' 'check: failed: bad'

# The summary goes to stderr, so it survives `npm run check > /dev/null`.
case $err in
  *'check: not run: skip'*'check: failed: bad'*) pass check_summary_on_stderr ;;
  *) fail check_summary_on_stderr "stderr: $err" ;;
esac

# Only the file counts, not the gate's words, and only from a gate that
# exited 0.
check words_are_not_read '' - says
expect check_words_are_not_read 0
case $out in *'check: not run'*) fail check_words_alone_are_not_a_skip "$out" ;; *) pass check_words_alone_are_not_a_skip ;; esac

check not_run_with_failure '' - skipfail
expect check_not_run_with_failure 1 'check: failed: skipfail'
case $out in *'check: not run'*) fail check_failure_is_not_a_skip "$out" ;; *) pass check_failure_is_not_a_skip ;; esac

# A gate that leaves a child running does not hold the check up.
start=$(date +%s)
check lingering_child '' - lingers ok
took=$(($(date +%s) - start))
if [ "$status" -eq 0 ] && [ "$took" -lt 4 ]; then pass check_does_not_wait_for_a_gates_child; else fail check_does_not_wait_for_a_gates_child "exit $status after ${took}s"; fi

check no_gates '' -
expect check_no_gates 2 'check: name at least one gate'

# The package manager that started the script runs the gates; run directly,
# the lock file decides, and npm is the default.
check agent_pnpm 'pnpm/10.4.1 npm/? node/v24.11.1 darwin arm64' - ok
called check_agent_pnpm 'pnpm run ok;'
check agent_yarn 'yarn/4.9.1 npm/? node/v24.11.1 darwin arm64' - ok
called check_agent_yarn 'yarn run ok;'
check agent_bun 'bun/1.3.2 npm/? node/v24.3.0 darwin arm64' - ok
called check_agent_bun 'bun run ok;'
check agent_beats_lock 'npm/11.6.2 node/v24.11.1 darwin arm64 workspaces/false' pnpm-lock.yaml ok
called check_agent_beats_lock 'npm run ok;'
check lock_pnpm '' pnpm-lock.yaml ok
called check_lock_pnpm 'pnpm run ok;'
check lock_yarn '' yarn.lock ok
called check_lock_yarn 'yarn run ok;'
check lock_bun '' bun.lock ok
called check_lock_bun 'bun run ok;'
check lock_bun_binary '' bun.lockb ok
called check_lock_bun_binary 'bun run ok;'
check unknown_agent 'deno/2.0.0' - ok
called check_unknown_agent_is_npm 'npm run ok;'

# --- needs-env.sh ---

# needs NAME ENV-ASSIGNMENTS -- ARGUMENTS: runs needs-env.sh in a fresh folder
# with the given VAR=value assignments (CI and DATABASE_URL start unset) and
# ARGUMENTS. When $ENVFILE is set, its text (printf %b format) is written to
# .env first. The command the tests pass writes "ran" to ran.txt. Sets
# $status, $out and $ran (yes or no).
needs() {
  d=$work/needs-$1
  shift
  mkdir -p "$d/scripts"
  cp "$T/needs-env.sh" "$d/scripts/"
  [ -z "${ENVFILE+x}" ] || printf '%b' "$ENVFILE" > "$d/.env"
  assigns=
  while [ "$1" != -- ]; do assigns="$assigns $1"; shift; done
  shift
  status=0
  # shellcheck disable=SC2086
  out=$(cd "$d" && env -u CI -u DATABASE_URL $assigns sh scripts/needs-env.sh "$@" 2>&1) || status=$?
  ran=no
  [ ! -f "$d/ran.txt" ] || ran=yes
}
RUN='echo ran > ran.txt'

# ran_is CASE WANT: the command ran (yes) or did not (no).
ran_is() {
  if [ "$ran" = "$2" ]; then pass "$1"; else fail "$1" "command ran: $ran, want $2; output: $out"; fi
}

unset ENVFILE
needs set_in_env DATABASE_URL=postgres://localhost/app -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_set_in_env 0
ran_is needs_set_in_env_runs yes

needs unset -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_unset 0 'test:race: not run: DATABASE_URL is not set in the environment. CI runs this gate.'
ran_is needs_unset_does_not_run no

needs empty DATABASE_URL= -- test:race DATABASE_URL -- sh -c "$RUN"
expect needs_empty 0 'test:race: not run'
ran_is needs_empty_does_not_run no

# In CI the gate never skips: the command runs and its failure is the gate's.
needs ci_unset CI=true -- test:race DATABASE_URL -- sh -c "$RUN; exit 7"
expect needs_ci_unset 7
ran_is needs_ci_unset_runs yes
case $out in *'not run'*) fail needs_ci_never_says_not_run "$out" ;; *) pass needs_ci_never_says_not_run ;; esac

# The command's exit status and arguments pass through.
needs status DATABASE_URL=x -- test DATABASE_URL -- sh -c 'echo "got: $1"; exit 3' sh 'two words'
expect needs_status_and_arguments 3 'got: two words'

# A value in a named env file counts; the forms dotenv files use.
for form in 'plain|DATABASE_URL=postgres://localhost/app\n' \
  'export|export DATABASE_URL=postgres://localhost/app\n' \
  'quoted|DATABASE_URL="postgres://localhost/app"\n' \
  'spaced|  DATABASE_URL = postgres://localhost/app\n' \
  'later_line|# settings\nPORT=3000\nDATABASE_URL=postgres://localhost/app\n'; do
  ENVFILE=${form#*|}
  needs "file_${form%%|*}" -- test DATABASE_URL .env -- sh -c "$RUN"
  if [ "$status" -eq 0 ] && [ "$ran" = yes ]; then pass "needs_file_${form%%|*}"; else fail "needs_file_${form%%|*}" "exit $status, ran: $ran; output: $out"; fi
done

# A file that does not set it does not count: empty, commented out, or another
# variable whose name only contains this one.
for form in 'empty|DATABASE_URL=\n' \
  'empty_quotes|DATABASE_URL=""\n' \
  'empty_single_quotes|DATABASE_URL='"''"'\n' \
  'only_comment|DATABASE_URL= # set me\n' \
  'commented_out|# DATABASE_URL=postgres://localhost/app\n' \
  'longer_name|DATABASE_URL_TEST=postgres://localhost/app\n' \
  'prefixed_name|MY_DATABASE_URL=postgres://localhost/app\n' \
  'no_equals|DATABASE_URL postgres://localhost/app\n'; do
  ENVFILE=${form#*|}
  needs "nofile_${form%%|*}" -- test DATABASE_URL .env -- sh -c "$RUN"
  if [ "$status" -eq 0 ] && [ "$ran" = no ]; then
    case $out in
      *'test: not run: DATABASE_URL is not set in the environment or .env. CI runs this gate.'*) pass "needs_file_${form%%|*}" ;;
      *) fail "needs_file_${form%%|*}" "output: $out" ;;
    esac
  else
    fail "needs_file_${form%%|*}" "exit $status, ran: $ran; output: $out"
  fi
done
unset ENVFILE

# An empty value followed by a carriage return, as an editor on Windows saves
# it, is still empty; a byte-order mark before the name does not hide it.
ENVFILE='DATABASE_URL=\r\n'
needs file_crlf_empty -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_file_crlf_empty_does_not_run no
ENVFILE='\357\273\277DATABASE_URL=postgres://localhost/app\n'
needs file_byte_order_mark -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_file_byte_order_mark_runs yes

# An empty variable in the environment does not hide a value in the file, and
# an empty CI is not CI.
ENVFILE='DATABASE_URL=postgres://localhost/app\n'
needs env_empty_file_set DATABASE_URL= -- test DATABASE_URL .env -- sh -c "$RUN"
ran_is needs_env_empty_file_set_runs yes
unset ENVFILE
needs ci_empty CI= -- test DATABASE_URL -- sh -c "$RUN"
expect needs_ci_empty 0 'test: not run'
ran_is needs_ci_empty_does_not_run no

# A skipped gate writes its name to the file check.sh names, and a gate that
# ran writes nothing.
: > "$work/needs-marker"
needs tells_check CHECK_NOT_RUN="$work/needs-marker" -- test:race DATABASE_URL -- sh -c "$RUN"
if [ "$(cat "$work/needs-marker")" = test:race ] && [ "$ran" = no ]; then pass needs_tells_check; else fail needs_tells_check "file: $(cat "$work/needs-marker"), ran: $ran"; fi
: > "$work/needs-marker"
needs ran_tells_nothing CHECK_NOT_RUN="$work/needs-marker" DATABASE_URL=x -- test:race DATABASE_URL -- sh -c "$RUN"
if [ ! -s "$work/needs-marker" ] && [ "$ran" = yes ]; then pass needs_ran_tells_nothing; else fail needs_ran_tells_nothing "file: $(cat "$work/needs-marker"), ran: $ran"; fi

# A named file that does not exist is not an error, and a second file counts.
needs file_missing -- test DATABASE_URL .env.local -- sh -c "$RUN"
expect needs_file_missing 0 'not run: DATABASE_URL is not set in the environment or .env.local.'
ran_is needs_file_missing_does_not_run no

ENVFILE='DATABASE_URL=postgres://localhost/app\n'
needs second_file -- test DATABASE_URL .env.local .env -- sh -c "$RUN"
ran_is needs_second_file_runs yes
unset ENVFILE

# Wrong use is refused before anything runs.
needs no_separator DATABASE_URL=x -- test DATABASE_URL sh -c "$RUN"
expect needs_no_separator 2 'needs-env: usage'
ran_is needs_no_separator_does_not_run no

needs no_command DATABASE_URL=x -- test DATABASE_URL --
expect needs_no_command 2 'needs-env: usage'

needs bad_name -- test 'DATABASE_URL;echo' -- sh -c "$RUN"
expect needs_bad_name 2 'is not a variable name'
ran_is needs_bad_name_does_not_run no
needs digit_name -- test 1DATABASE_URL -- sh -c "$RUN"
expect needs_digit_name 2 'is not a variable name' 

# check.sh lists a gate that needs-env.sh skipped.
d=$work/needs-in-check
mkdir -p "$d/scripts"
cp "$T/check.sh" "$T/needs-env.sh" "$d/scripts/"
printf '%s\n' '{"name":"x","version":"1.0.0","scripts":{"test:race":"sh scripts/needs-env.sh test:race DATABASE_URL -- false","lint":"true"}}' > "$d/package.json"
if command -v npm > /dev/null 2>&1; then
  status=0
  out=$(cd "$d" && env -u CI -u DATABASE_URL npm_config_user_agent=npm/0 sh scripts/check.sh test:race lint 2>&1) || status=$?
  expect needs_listed_by_check 0 'check: not run: test:race'
  status=0
  out=$(cd "$d" && env -u DATABASE_URL CI=true npm_config_user_agent=npm/0 sh scripts/check.sh test:race lint 2>&1) || status=$?
  expect needs_fails_in_ci_through_check 1 'check: failed: test:race'
else
  fail needs_listed_by_check "npm not found"
fi

# The reference check script and both fixtures go through the shipped script.
want_check='"check": "sh scripts/check.sh format:check lint typecheck test test:race audit secrets rules"'
if grep -qF "$want_check" "$ref"; then pass reference_check_script; else fail reference_check_script "$ref lacks $want_check"; fi
for fx in booking ci-service; do
  dir=$root/evals/better-code-typescript/fixtures/$fx
  if cmp -s "$T/check.sh" "$dir/scripts/check.sh" && grep -qF "$want_check" "$dir/package.json"; then
    pass "fixture_check_script_$fx"
  else
    fail "fixture_check_script_$fx" "$dir: scripts/check.sh differs from the template, or package.json lacks $want_check"
  fi
  if cmp -s "$T/needs-env.sh" "$dir/scripts/needs-env.sh" \
    && [ "$(cd "$dir" && node -p 'const s = require("./package.json").scripts; [s.test, s["test:race"]].every((c) => c.startsWith("sh scripts/needs-env.sh ")) ? "guarded" : "open"')" = guarded ]; then
    pass "fixture_needs_env_$fx"
  else
    fail "fixture_needs_env_$fx" "$dir: scripts/needs-env.sh differs from the template, or test and test:race do not go through it"
  fi
done

# Every skill's copy of needs-env.sh matches shared/templates/needs-env.sh.
ok=1
for copy in "$root"/skills/*/templates/needs-env.sh; do
  if ! cmp -s "$root/shared/templates/needs-env.sh" "$copy"; then
    fail needs_env_copies_match "${copy#"$root"/} differs from shared/templates/needs-env.sh"
    ok=0
  fi
done
[ "$ok" -eq 1 ] && pass needs_env_copies_match

# oxlintrc.json must be strict JSON (no comments), so formatters such as
# Prettier and JSON parsers accept .oxlintrc.json without failing.
if node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$T/oxlintrc.json" 2> /dev/null; then
  pass oxlintrc_strict_json
else
  fail oxlintrc_strict_json "$T/oxlintrc.json is not valid strict JSON"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
