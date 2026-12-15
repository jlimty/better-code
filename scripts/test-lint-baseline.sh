#!/bin/sh
# Tests for the TypeScript lint baseline, skills/better-code-typescript/
# templates/lint-baseline.mjs. Each case runs the real script in a fresh
# directory and prints PASS or FAIL; exits 1 if any failed.
#
# Test double: node_modules/oxlint/bin/oxlint in each test directory, where
# the script looks for the project's oxlint. It prints the file named by
# FAKE_OXLINT and exits FAKE_STATUS (1 by default, as oxlint does with
# findings). No registry is contacted. scripts/test-lint-templates.sh runs the script with
# the real oxlint.
# Needs node; a missing one fails. Run from anywhere:
#   sh scripts/test-lint-baseline.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
script=$root/skills/better-code-typescript/templates/lint-baseline.mjs
work=$(mktemp -d "${TMPDIR:-/tmp}/test-lint-baseline.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

command -v node > /dev/null 2>&1 || { echo "test-lint-baseline: node not found" >&2; exit 1; }

# double DIR: put the oxlint double in DIR.
double() {
  mkdir -p "$1/node_modules/oxlint/bin"
  cat > "$1/node_modules/oxlint/bin/oxlint" <<'EOF'
process.stdout.write(require("node:fs").readFileSync(process.env.FAKE_OXLINT));
if (process.env.FAKE_SIGNAL) {
	process.kill(process.pid, process.env.FAKE_SIGNAL);
}
process.exit(Number(process.env.FAKE_STATUS ?? 1));
EOF
}

# findings FILE RULE...: an oxlint JSON report with one error for each
# "path:rule" argument; "path:" gives an error with no rule, as oxlint prints
# for an unused disable comment; "path:rule:warning" gives a warning.
findings() {
  _out=$1
  shift
  {
    printf '{ "diagnostics": ['
    _sep=
    for _f in "$@"; do
      _path=${_f%%:*}
      _rest=${_f#*:}
      _rule=${_rest%%:*}
      _sev=error
      case $_rest in *:warning) _sev=warning ;; esac
      printf '%s{"message": "m", ' "$_sep"
      [ -z "$_rule" ] || printf '"code": "%s", ' "$_rule"
      printf '"severity": "%s", "filename": "%s", "labels": [{"span": {"line": 3}}]}' "$_sev" "$_path"
      _sep=,
    done
    printf '], "number_of_files": 1 }\n'
  } > "$_out"
}

# run DIR REPORT [ARG]: the script in DIR with the double printing REPORT.
run() {
  status=0
  out=$(cd "$1" && FAKE_OXLINT="$2" FAKE_STATUS="${FAKE_STATUS:-1}" node "$script" ${3:+"$3"} 2>&1) || status=$?
}

# expect CASE STATUS SUBSTRING...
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

two="$work/two.json"
findings "$two" 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/b.ts:typescript(no-floating-promises)'
none="$work/none.json"
findings "$none"

# No baseline and no findings passes; no baseline and a finding fails.
d="$work/clean"; mkdir -p "$d"; double "$d"
FAKE_STATUS=0 run "$d" "$none"
expect clean_without_baseline 0 'no finding beyond the 0 recorded'
run "$d" "$two"
expect finding_without_baseline 1 'new findings' 'src/a.ts eslint(no-empty): 2, recorded 0' 'line 3: m'

# --init records the findings, and the gate then passes on the same findings.
d="$work/init"; mkdir -p "$d"; double "$d"
run "$d" "$two" --init
expect init_records 0 'recorded 3 findings'
if [ "$(jq -c . "$d/.oxlint-baseline.json")" = '{"src/a.ts eslint(no-empty)":2,"src/b.ts typescript(no-floating-promises)":1}' ]; then
  pass init_baseline_content
else
  fail init_baseline_content "$(cat "$d/.oxlint-baseline.json")"
fi
run "$d" "$two"
expect same_findings_pass 0 'no finding beyond the 3 recorded'

# --init never replaces a baseline.
run "$d" "$none" --init
expect init_refuses_existing 2 'exists'

# One more finding of a recorded rule in a recorded file fails.
more="$work/more.json"
findings "$more" 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/b.ts:typescript(no-floating-promises)'
run "$d" "$more"
expect one_more_fails 1 'src/a.ts eslint(no-empty): 3, recorded 2'

# A new rule in a recorded file, and a new file, both fail.
other="$work/other.json"
findings "$other" 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/b.ts:typescript(no-floating-promises)' 'src/a.ts:eslint(no-unused-vars)' 'src/c.ts:eslint(no-empty)'
run "$d" "$other"
expect new_rule_and_file_fail 1 'src/a.ts eslint(no-unused-vars): 1, recorded 0' 'src/c.ts eslint(no-empty): 1, recorded 0'

# A finding with no rule is counted under its own name.
norule="$work/norule.json"
findings "$norule" 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/b.ts:typescript(no-floating-promises)' 'src/a.ts:'
run "$d" "$norule"
expect finding_without_rule_fails 1 'src/a.ts (no rule): 1, recorded 0'

# A warning is not a finding.
warn="$work/warn.json"
findings "$warn" 'src/a.ts:eslint(no-empty)' 'src/a.ts:eslint(no-empty)' 'src/b.ts:typescript(no-floating-promises)' 'src/c.ts:eslint(no-console):warning'
run "$d" "$warn"
expect warning_ignored 0 'no finding beyond the 3 recorded'

# Fewer findings than recorded fails until --update lowers the baseline.
fewer="$work/fewer.json"
findings "$fewer" 'src/a.ts:eslint(no-empty)'
run "$d" "$fewer"
expect stale_baseline_fails 1 'fewer findings than recorded' 'src/a.ts eslint(no-empty): 1, recorded 2' 'src/b.ts typescript(no-floating-promises): 0, recorded 1'

# --update never raises a count or adds a key, and leaves the file alone.
before=$(cat "$d/.oxlint-baseline.json")
run "$d" "$other" --update
expect update_refuses_to_raise 1 'never raises a count' 'src/c.ts eslint(no-empty): 1, recorded 0'
[ "$(cat "$d/.oxlint-baseline.json")" = "$before" ] && pass update_refusal_keeps_baseline || fail update_refusal_keeps_baseline "$(cat "$d/.oxlint-baseline.json")"

# --update lowers the counts and drops a key that reached zero.
run "$d" "$fewer" --update
expect update_lowers 0 '1 findings recorded, down from 3'
if [ "$(jq -c . "$d/.oxlint-baseline.json")" = '{"src/a.ts eslint(no-empty)":1}' ]; then
  pass update_baseline_content
else
  fail update_baseline_content "$(cat "$d/.oxlint-baseline.json")"
fi
run "$d" "$fewer"
expect updated_baseline_passes 0 'no finding beyond the 1 recorded'

# oxlint output that is not a findings list is an error, never a pass.
broken="$work/broken.txt"
echo 'Failed to parse oxlint configuration file.' > "$broken"
run "$d" "$broken"
expect unreadable_output_is_error 2 'oxlint output is not JSON' 'Failed to parse'
: > "$work/empty.txt"
FAKE_STATUS=0 run "$d" "$work/empty.txt"
expect empty_output_is_error 2 'oxlint output is not JSON'
echo '{"number_of_files": 1}' > "$work/nolist.json"
FAKE_STATUS=0 run "$d" "$work/nolist.json"
expect missing_list_is_error 2 'printed no findings list'

# A project with no oxlint installed is an error, even with one on PATH.
d3="$work/noinstall"; mkdir -p "$d3/bin"
printf '#!/bin/sh\necho "{ \\"diagnostics\\": [] }"\n' > "$d3/bin/oxlint"
chmod +x "$d3/bin/oxlint"
status=0
out=$(cd "$d3" && PATH="$d3/bin:$PATH" node "$script" 2>&1) || status=$?
expect missing_oxlint_is_error 2 'oxlint did not start' 'node_modules/oxlint/bin/oxlint is not there'

# oxlint terminating by signal or unexpected exit status fails (exit 2) even if
# stdout happens to parse as JSON.
status=0
out=$(cd "$d" && FAKE_OXLINT="$fewer" FAKE_SIGNAL="SIGTERM" node "$script" 2>&1) || status=$?
expect signal_exit_is_error 2 'terminated by signal SIGTERM'

status=0
out=$(cd "$d" && FAKE_OXLINT="$fewer" FAKE_STATUS=2 node "$script" 2>&1) || status=$?
expect exit_2_with_valid_json_is_error 2 'oxlint failed with exit 2'

status=0
out=$(cd "$d" && FAKE_OXLINT="$fewer" FAKE_STATUS=101 node "$script" 2>&1) || status=$?
expect exit_101_with_valid_json_is_error 2 'oxlint failed with exit 101'

echo 'null' > "$work/null.json"
FAKE_STATUS=0 run "$d" "$work/null.json"
expect null_output_is_error 2 'printed no findings list'

# A baseline that is not JSON, not a plain object, or has invalid counts is an
# error, and so is an unknown argument.
d2="$work/badbase"; mkdir -p "$d2"; double "$d2"
echo 'not json' > "$d2/.oxlint-baseline.json"
run "$d2" "$two"
expect bad_baseline_is_error 2 'not valid JSON'

for bad in 'null:null' 'array:[]' 'string:"x"' 'number:42'; do
  name=${bad%%:*}
  printf '%s\n' "${bad#*:}" > "$d2/.oxlint-baseline.json"
  run "$d2" "$two"
  expect "baseline_non_object_$name" 2 'must be a JSON object'
done

for bad in 'neg:-1' 'float:1.5' 'string:"2"' 'null:null' 'bool:true'; do
  name=${bad%%:*}
  printf '{"src/a.ts eslint(no-empty)":%s}\n' "${bad#*:}" > "$d2/.oxlint-baseline.json"
  run "$d2" "$two"
  expect "baseline_bad_value_$name" 2 'has invalid count'
done

# Prototype property names in baseline or findings do not collide with Object.prototype.
proto="$work/proto.json"
findings "$proto" 'toString:'
d4="$work/proto"; mkdir -p "$d4"; double "$d4"
run "$d4" "$proto" --init
expect proto_key_init 0 'recorded 1 findings'
run "$d4" "$proto"
expect proto_key_pass 0 'no finding beyond the 1 recorded'

run "$d" "$two" --reset
expect unknown_argument_is_error 2 'unknown argument'

if [ "$failures" -ne 0 ]; then
  echo "test-lint-baseline: $failures failed"
  exit 1
fi
echo "test-lint-baseline: all passed"
