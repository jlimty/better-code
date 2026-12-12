#!/bin/sh
# Tests for skills/better-code-go/templates/coverage-gate.sh and the `test`
# recipe of both Go eval fixtures' Makefiles. The recipe cases build a tiny Go
# module in a fresh directory with a fixture's Makefile and gate, and run its
# real `make test` with real `go test`. The gate cases feed the shipped gate
# synthetic profiles. Prints PASS or FAIL per case; exits 1 if any failed.
# Needs go and make; a missing one fails. Run from anywhere:
#   sh scripts/test-go-coverage.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
GATE=$root/skills/better-code-go/templates/coverage-gate.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/test-go-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in go make; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-go-coverage: $tool not found" >&2; exit 1; }
done

# expect CASE STATUS SUBSTRING...: the last run exited STATUS (any non-zero
# for "nonzero") and its output has every SUBSTRING.
expect() {
  c=$1
  want=$2
  shift 2
  if [ "$want" = nonzero ]; then
    [ "$status" -ne 0 ] || { fail "$c" "exit 0, want non-zero; output: $out"; return; }
  elif [ "$status" -ne "$want" ]; then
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

# expect_absent CASE SUBSTRING: the last run's output lacks SUBSTRING.
expect_absent() {
  case $out in
    *"$2"*) fail "$1" "output has '$2': $out" ;;
    *) ;;
  esac
}

# --- the fixture recipe on a real module ---

# module FIXTURE: a module in $d with internal/a/b at 0% from its own tests and
# internal/a-b at 100%, whose old profile names were the same file.
module() {
  d=$work/$1-module
  rm -rf "$d"
  mkdir -p "$d/scripts" "$d/internal/a/b" "$d/internal/a-b"
  cp "$root/evals/better-code-go/fixtures/$1/Makefile" "$d/Makefile"
  cp "$GATE" "$d/scripts/coverage-gate.sh"
  printf 'module example.com/m\n\ngo 1.21\n' > "$d/go.mod"
  printf 'package b\n\nfunc F(x int) int {\n\tif x > 0 {\n\t\treturn 1\n\t}\n\treturn 0\n}\n' > "$d/internal/a/b/b.go"
  printf 'package b\n\nimport "testing"\n\nfunc TestNothing(t *testing.T) {}\n' > "$d/internal/a/b/b_test.go"
  printf 'package ab\n\nfunc G() int {\n\treturn 1\n}\n' > "$d/internal/a-b/ab.go"
  printf 'package ab\n\nimport "testing"\n\nfunc TestG(t *testing.T) {\n\tif G() != 1 {\n\t\tt.Fatal("G")\n\t}\n}\n' > "$d/internal/a-b/ab_test.go"
}

# make_test CRITICAL: runs `make test` in $d with a total floor of 0.
make_test() {
  status=0
  out=$(cd "$d" && make -s test COVERAGE_MIN=0 CRITICAL="$1" 2>&1) || status=$?
}

for fixture in booking ci-service; do
  module "$fixture"
  # The covered package last: with one shared file name it read 100% for both.
  make_test 'internal/a/b:95 internal/a-b:95'
  expect "colliding_names_covered_last_$fixture" nonzero 'FAIL: internal/a/b (own tests) coverage is below 95%'
  expect_absent "colliding_names_covered_last_$fixture" 'FAIL: internal/a-b'
  make_test 'internal/a-b:95 internal/a/b:95'
  expect "colliding_names_covered_first_$fixture" nonzero 'FAIL: internal/a/b (own tests) coverage is below 95%'
  expect_absent "colliding_names_covered_first_$fixture" 'FAIL: internal/a-b'
  for f in coverage.out coverage-critical-1.out coverage-critical-2.out; do
    [ -f "$d/$f" ] || fail "indexed_profiles_$fixture" "no $f after make test"
  done

  # The control: both packages covered.
  printf 'package b\n\nimport "testing"\n\nfunc TestF(t *testing.T) {\n\tif F(1) != 1 || F(0) != 0 {\n\t\tt.Fatal("F")\n\t}\n}\n' > "$d/internal/a/b/b_test.go"
  make_test 'internal/a/b:95 internal/a-b:95'
  expect "both_covered_$fixture" 0 'internal/a/b (own tests): 3 of 3 statements = 100.0%' 'internal/a-b (own tests): 1 of 1 statements = 100.0%'

  # A failing test stops the recipe, and the profiles of the last good run are
  # gone, so they cannot pass the gate afterwards.
  printf 'package ab\n\nimport "testing"\n\nfunc TestG(t *testing.T) {\n\tt.Fatal("broken")\n}\n' > "$d/internal/a-b/ab_test.go"
  make_test 'internal/a/b:95 internal/a-b:95'
  expect "failed_test_stops_$fixture" nonzero 'broken'
  expect_absent "failed_test_stops_$fixture" 'statements ='
  status=0
  out=$(cd "$d" && COVERAGE_MIN=0 CRITICAL='internal/a/b:95 internal/a-b:95' sh scripts/coverage-gate.sh 2>&1) || status=$?
  expect "stale_profiles_removed_$fixture" 1 'coverage-critical-1.out not found'
done

# --- the shipped gate on synthetic profiles ---

# gate NAME: a scratch project in $d holding a copy of the gate.
gate() {
  d=$work/gate-$1
  mkdir -p "$d/scripts"
  cp "$GATE" "$d/scripts/coverage-gate.sh"
}

# profile FILE COVERED MISSED: a profile with one block of COVERED statements
# that ran and one of MISSED statements that did not.
profile() {
  {
    echo 'mode: atomic'
    [ "$2" -eq 0 ] || echo "example.com/m/x.go:1.1,2.2 $2 1"
    [ "$3" -eq 0 ] || echo "example.com/m/x.go:3.1,4.2 $3 0"
  } > "$d/$1"
}

# run_gate CRITICAL [MIN]: runs the gate in $d.
run_gate() {
  status=0
  out=$(cd "$d" && COVERAGE_MIN=${2:-0} CRITICAL="$1" sh scripts/coverage-gate.sh 2>&1) || status=$?
}

gate exact_floor
profile coverage.out 95 5
profile coverage-critical-1.out 95 5
run_gate 'internal/x:95' 95
expect exact_floor 0 'total: 95 of 100 statements = 95.0% (minimum 95%)' 'internal/x (own tests): 95 of 100 statements = 95.0% (minimum 95%)'

gate below_floor
profile coverage.out 100 0
profile coverage-critical-1.out 94 6
run_gate 'internal/x:95'
expect below_floor 1 'internal/x (own tests): 94 of 100 statements = 94.0%' 'FAIL: internal/x (own tests) coverage is below 95%'

gate total_below_floor
profile coverage.out 79 21
profile coverage-critical-1.out 100 0
run_gate 'internal/x:95' 80
expect total_below_floor 1 'FAIL: total coverage is below 80%'

gate zero_statements
profile coverage.out 1 0
profile coverage-critical-1.out 0 0
run_gate 'internal/x:95'
expect zero_statements 1 'FAIL: internal/x (own tests) has no statements in its coverage profile'

gate missing_profile
profile coverage.out 1 0
run_gate 'internal/x:95'
expect missing_profile 1 'coverage-critical-1.out not found'

gate missing_total
profile coverage-critical-1.out 1 0
run_gate 'internal/x:95'
expect missing_total 1 'coverage.out not found'

gate empty_critical
profile coverage.out 1 0
run_gate ''
expect empty_critical 1 'CRITICAL is empty'

gate root_package
profile coverage.out 1 0
profile coverage-critical-1.out 1 0
run_gate '.:95'
expect root_package 0 '. (own tests): 1 of 1 statements = 100.0%'

# A block listed twice counts once, and is covered if any copy ran.
gate repeated_blocks
profile coverage.out 1 0
{
  echo 'mode: atomic'
  echo 'example.com/m/x.go:1.1,2.2 10 0'
  echo 'example.com/m/x.go:1.1,2.2 10 3'
  echo 'example.com/m/x.go:3.1,4.2 10 0'
  echo 'example.com/m/x.go:3.1,4.2 10 0'
} > "$d/coverage-critical-1.out"
run_gate 'internal/x:50'
expect repeated_blocks 0 'internal/x (own tests): 10 of 20 statements = 50.0%'

# Each entry reads its own profile, in order, and the first failure survives a
# later success.
gate first_failure_survives
profile coverage.out 1 0
profile coverage-critical-1.out 0 10
profile coverage-critical-2.out 10 0
run_gate 'internal/low:95 internal/high:95'
expect first_failure_survives 1 'FAIL: internal/low (own tests) coverage is below 95%' 'internal/high (own tests): 10 of 10 statements = 100.0%'

# The fixtures carry a copy of the gate; it must match the template.
ok=1
for f in booking ci-service; do
  if ! cmp -s "$GATE" "$root/evals/better-code-go/fixtures/$f/scripts/coverage-gate.sh"; then
    fail fixture_copies_match "$f/scripts/coverage-gate.sh differs from the template or is missing"
    ok=0
  fi
done
[ "$ok" -eq 1 ] && pass fixture_copies_match

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
