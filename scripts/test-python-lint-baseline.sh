#!/bin/sh
# Tests for the Python Ruff lint baseline,
# skills/better-code-python/templates/lint_baseline.py. Each case runs the real
# script in a fresh directory and prints PASS or FAIL; exits 1 if any failed.
#
# Test double: a tiny `ruff` package on PYTHONPATH (`python -m ruff`). It
# verifies the expected arguments (`check --output-format=json .`), prints the
# file named by FAKE_RUFF (substituting __ROOT__ with the project's resolved
# path so absolute Ruff paths are tested), and exits FAKE_STATUS (1 by default,
# as Ruff does with findings) or kills itself with FAKE_SIGNAL.
# Needs python3 and jq; a missing one fails. Run from anywhere:
#   sh scripts/test-python-lint-baseline.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
script=$root/skills/better-code-python/templates/lint_baseline.py
work=$(mktemp -d "${TMPDIR:-/tmp}/test-python-lint-baseline.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in python3 jq; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-python-lint-baseline: $tool not found" >&2; exit 1; }
done

mkdir -p "$work/fake/ruff"
: > "$work/fake/ruff/__init__.py"
cat > "$work/fake/ruff/__main__.py" <<'PY'
import os
import signal
import sys
from pathlib import Path

args = sys.argv[1:]
if args != ["check", "--output-format=json", "."]:
    print(f"ruff double: unexpected args {args!r}", file=sys.stderr)
    sys.exit(97)
text = Path(os.environ["FAKE_RUFF"]).read_text(encoding="utf-8")
text = text.replace("__ROOT__", Path.cwd().resolve().as_posix())
sys.stdout.write(text)
sys.stdout.flush()
sig = os.environ.get("FAKE_SIGNAL")
if sig:
    os.kill(os.getpid(), getattr(signal, sig))
sys.exit(int(os.environ.get("FAKE_STATUS", "1")))
PY

# findings FILE SPEC...: a Ruff JSON array with one finding per "path:code"
# (absolute path via __ROOT__); "path:" gives code=null; "path:code:warning"
# gives severity=warning; "path:code:nosev" omits the severity key (older Ruff).
findings() {
  _out=$1
  shift
  {
    printf '['
    _sep=
    for _f in "$@"; do
      _path=${_f%%:*}
      _rest=${_f#*:}
      _code=${_rest%%:*}
      _sev=error
      case $_rest in
        *:warning) _sev=warning ;;
        *:nosev) _sev= ;;
      esac
      printf '%s{"filename": "__ROOT__/%s", ' "$_sep" "$_path"
      if [ -z "$_code" ]; then
        printf '"code": null, '
      else
        printf '"code": "%s", ' "$_code"
      fi
      if [ -n "$_sev" ]; then
        printf '"severity": "%s", ' "$_sev"
      fi
      printf '"message": "m", "location": {"row": 4, "column": 1}}'
      _sep=,
    done
    printf ']\n'
  } > "$_out"
}

# run DIR REPORT [ARG...]: runs lint_baseline.py in DIR with the fake ruff.
run() {
  _dir=$1
  _rep=$2
  shift 2
  status=0
  out=$(cd "$_dir" && PYTHONPATH="$work/fake" FAKE_RUFF="$_rep" FAKE_STATUS="${FAKE_STATUS:-1}" FAKE_SIGNAL="${FAKE_SIGNAL:-}" \
    python3 "$script" "$@" 2>&1) || status=$?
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
findings "$two" 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/b.py:TID251:nosev'
none="$work/none.json"
findings "$none"

# No baseline and no findings passes; no baseline and a finding fails.
d="$work/clean"; mkdir -p "$d"
FAKE_STATUS=0
run "$d" "$none"
unset FAKE_STATUS
expect clean_without_baseline 0 'no finding beyond the 0 recorded'
run "$d" "$two"
expect finding_without_baseline 1 'new findings' 'src/a.py BLE001: 2, recorded 0' 'line 4: m'

# --init records relative POSIX paths, and the gate passes on the same findings.
d="$work/init"; mkdir -p "$d"
run "$d" "$two" --init
expect init_records 0 'recorded 3 findings'
if [ "$(jq -c . "$d/.ruff-baseline.json")" = '{"src/a.py BLE001":2,"src/b.py TID251":1}' ]; then
  pass init_baseline_content
else
  fail init_baseline_content "$(cat "$d/.ruff-baseline.json")"
fi
run "$d" "$two"
expect same_findings_pass 0 'no finding beyond the 3 recorded'

# --init never replaces a baseline.
run "$d" "$none" --init
expect init_refuses_existing 2 'exists'

# One more finding of a recorded rule in a recorded file fails.
more="$work/more.json"
findings "$more" 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/b.py:TID251'
run "$d" "$more"
expect one_more_fails 1 'src/a.py BLE001: 3, recorded 2'

# A new rule in a recorded file, and a new file, both fail.
other="$work/other.json"
findings "$other" 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/b.py:TID251' 'src/a.py:F401' 'src/c.py:BLE001'
run "$d" "$other"
expect new_rule_and_file_fail 1 'src/a.py F401: 1, recorded 0' 'src/c.py BLE001: 1, recorded 0'

# A finding with code=null is counted under "(no rule)".
norule="$work/norule.json"
findings "$norule" 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/b.py:TID251' 'src/a.py:'
run "$d" "$norule"
expect finding_without_rule_fails 1 'src/a.py (no rule): 1, recorded 0'

# A non-error severity (warning) is ignored.
warn="$work/warn.json"
findings "$warn" 'src/a.py:BLE001' 'src/a.py:BLE001' 'src/b.py:TID251' 'src/c.py:F401:warning'
run "$d" "$warn"
expect warning_ignored 0 'no finding beyond the 3 recorded'

# Fewer findings than recorded fails until --update lowers the baseline.
fewer="$work/fewer.json"
findings "$fewer" 'src/a.py:BLE001'
run "$d" "$fewer"
expect stale_baseline_fails 1 'fewer findings than recorded' 'src/a.py BLE001: 1, recorded 2' 'src/b.py TID251: 0, recorded 1'

# --update never raises a count or adds a key, and leaves the file alone.
before=$(cat "$d/.ruff-baseline.json")
run "$d" "$other" --update
expect update_refuses_to_raise 1 'never raises a count' 'src/c.py BLE001: 1, recorded 0'
[ "$(cat "$d/.ruff-baseline.json")" = "$before" ] && pass update_refusal_keeps_baseline || fail update_refusal_keeps_baseline "$(cat "$d/.ruff-baseline.json")"

# --update lowers counts and drops keys that reached zero.
run "$d" "$fewer" --update
expect update_lowers 0 '1 findings recorded, down from 3'
if [ "$(jq -c . "$d/.ruff-baseline.json")" = '{"src/a.py BLE001":1}' ]; then
  pass update_baseline_content
else
  fail update_baseline_content "$(cat "$d/.ruff-baseline.json")"
fi
run "$d" "$fewer"
expect updated_baseline_passes 0 'no finding beyond the 1 recorded'

# Ruff output that is not a findings list, or unexpected exit/signal, is exit 2.
echo 'ruff failed: bad config' > "$work/broken.txt"
run "$d" "$work/broken.txt"
expect unreadable_output_is_error 2 'ruff output is not JSON'

: > "$work/empty.txt"
FAKE_STATUS=0
run "$d" "$work/empty.txt"
unset FAKE_STATUS
expect empty_output_is_error 2 'ruff output is not JSON'

echo '{"diagnostics": []}' > "$work/notlist.json"
FAKE_STATUS=0
run "$d" "$work/notlist.json"
unset FAKE_STATUS
expect not_a_list_is_error 2 'printed no findings list'

echo '["not a dict"]' > "$work/baddict.json"
FAKE_STATUS=0
run "$d" "$work/baddict.json"
unset FAKE_STATUS
expect malformed_diagnostic_is_error 2 'malformed diagnostic'

FAKE_STATUS=2
run "$d" "$fewer"
unset FAKE_STATUS
expect exit_2_with_valid_json_is_error 2 'ruff failed with exit 2'

FAKE_SIGNAL=SIGTERM
run "$d" "$fewer"
unset FAKE_SIGNAL
expect signal_exit_is_error 2 'terminated by signal'

# Missing ruff module fails with exit 2.
status=0
out=$(cd "$d" && PYTHONPATH="$work/empty-pypath" python3 "$script" 2>&1) || status=$?
expect missing_ruff_is_error 2 'ruff output is not JSON'

# Invalid baselines and bad CLI arguments fail with exit 2.
d2="$work/badbase"; mkdir -p "$d2"
echo 'not json' > "$d2/.ruff-baseline.json"
run "$d2" "$two"
expect bad_baseline_is_error 2 'not valid JSON'

for bad in 'null:null' 'array:[]' 'string:"x"' 'number:42'; do
  name=${bad%%:*}
  printf '%s\n' "${bad#*:}" > "$d2/.ruff-baseline.json"
  run "$d2" "$two"
  expect "baseline_non_object_$name" 2 'must be a JSON object'
done

for bad in 'neg:-1' 'float:1.5' 'string:"2"' 'null:null' 'bool:true'; do
  name=${bad%%:*}
  printf '{"src/a.py BLE001":%s}\n' "${bad#*:}" > "$d2/.ruff-baseline.json"
  run "$d2" "$two"
  expect "baseline_bad_value_$name" 2 'has invalid count'
done

run "$d" "$two" --reset
expect unknown_argument_is_error 2 'unknown argument'

run "$d" "$two" --init extra
expect extra_arguments_is_error 2 'unexpected arguments'

if [ "$failures" -ne 0 ]; then
  echo "test-python-lint-baseline: $failures failed"
  exit 1
fi
echo "test-python-lint-baseline: all passed"
