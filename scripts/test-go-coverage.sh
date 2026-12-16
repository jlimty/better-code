#!/bin/sh
# Tests for skills/better-code-go/templates/coverage-gate.sh and the Makefile
# targets in skills/better-code-go/references/go.md. The recipe cases build a
# tiny Go module in a fresh directory with the reference Makefile and gate, and
# run its real `make test` with real `go test`; the check cases run its
# `make check` over stand-in gates. The gate cases feed the shipped gate
# synthetic profiles, including the new-code baseline (COVERAGE_BASELINE). Prints PASS or FAIL per case; exits 1 if any failed.
# Needs go, make and python3; a missing one fails. Run from anywhere:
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

for tool in go make python3; do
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

# --- the reference Makefile on a real module ---

REF=$root/skills/better-code-go/references/go.md
REF_MK=$work/reference.mk
awk '
  /^## Makefile targets$/ { sec = 1; next }
  sec && /^```make$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$REF" > "$REF_MK"
[ -s "$REF_MK" ] || { echo "test-go-coverage: no Makefile block under '## Makefile targets' in $REF" >&2; exit 1; }

# module: a module in $d with internal/a/b at 0% from its own tests and
# internal/a-b at 100%, whose old profile names were the same file.
module() {
  d=$work/reference-module
  rm -rf "$d"
  mkdir -p "$d/scripts" "$d/internal/a/b" "$d/internal/a-b"
  cp "$REF_MK" "$d/Makefile"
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

module
# The covered package last: with one shared file name it read 100% for both.
make_test 'internal/a/b:95 internal/a-b:95'
expect colliding_names_covered_last nonzero 'FAIL: internal/a/b (own tests) coverage is below 95%'
expect_absent colliding_names_covered_last 'FAIL: internal/a-b'
make_test 'internal/a-b:95 internal/a/b:95'
expect colliding_names_covered_first nonzero 'FAIL: internal/a/b (own tests) coverage is below 95%'
expect_absent colliding_names_covered_first 'FAIL: internal/a-b'
for f in coverage.out coverage-critical-1.out coverage-critical-2.out; do
  [ -f "$d/$f" ] || fail indexed_profiles "no $f after make test"
done

# The control: both packages covered.
printf 'package b\n\nimport "testing"\n\nfunc TestF(t *testing.T) {\n\tif F(1) != 1 || F(0) != 0 {\n\t\tt.Fatal("F")\n\t}\n}\n' > "$d/internal/a/b/b_test.go"
make_test 'internal/a/b:95 internal/a-b:95'
expect both_covered 0 'internal/a/b (own tests): 3 of 3 statements = 100.0%' 'internal/a-b (own tests): 1 of 1 statements = 100.0%'

# A failing test does not stop the recipe: the critical runs and the gate
# still report, so one failure cannot hide the critical bars, and the target
# still fails.
printf 'package ab\n\nimport "testing"\n\nfunc TestG(t *testing.T) {\n\tt.Fatal("broken")\n}\n' > "$d/internal/a-b/ab_test.go"
make_test 'internal/a/b:95 internal/a-b:95'
expect failed_test_still_measures nonzero 'broken' 'internal/a/b (own tests): 3 of 3 statements = 100.0%'

# A package that does not build, or is gone, still gets a profile from go
# test, an empty one, so the gate never reads the last good run's numbers.
printf 'package ab\n\nfunc TestG( {\n' > "$d/internal/a-b/ab_test.go"
make_test 'internal/a/b:95 internal/a-b:95'
expect broken_build_has_no_numbers nonzero 'FAIL: internal/a-b (own tests) has no statements in its coverage profile'

# The reference `check` runs every gate after one fails (a nolintlint finding
# once hid govulncheck), and still fails. Stand-in gates come from MAKEFILES,
# which the recursive make reads too.
d=$work/reference-check
mkdir -p "$d"
cp "$REF_MK" "$d/Makefile"
printf 'lintfail:\n\t@echo "x.go:1:1: directive is unused (nolintlint)"; exit 1\nvulnstub:\n\t@echo "vuln ran"\nok1:\n\t@true\nskipstub:\n\t@echo "skipstub: not run" >&2; echo skipstub >> "$$CHECK_NOT_RUN"\nskipfail:\n\t@echo skipfail >> "$$CHECK_NOT_RUN"; exit 1\n' > "$d/stubs.mk"
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='lintfail vulnstub' 2>&1) || status=$?
expect check_runs_every_gate nonzero 'vuln ran' 'check: failed: lintfail'
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='ok1 vulnstub' 2>&1) || status=$?
expect check_passes_when_all_pass 0 'vuln ran'
expect_absent check_passes_when_all_pass 'check: failed'
expect_absent check_passes_when_all_pass 'check: not run'
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='skipstub ok1' 2>&1) || status=$?
expect check_not_run_named 0 'skipstub: not run' 'check: not run: skipstub'
expect_absent check_not_run_named 'check: not run: skipstub ok1'
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='skipfail ok1' 2>&1) || status=$?
expect check_failed_not_listed_as_skipped nonzero 'check: failed: skipfail'
expect_absent check_failed_not_listed_as_skipped 'check: not run'

# .PHONY keeps directories named check/ or test/ from making Make skip gates.
mkdir -p "$d/check"
status=0
out=$(cd "$d" && MAKEFILES=stubs.mk make -s check CHECK_GATES='lintfail vulnstub' 2>&1) || status=$?
expect check_phony_with_check_dir nonzero 'vuln ran' 'check: failed: lintfail'

module
printf 'package ab\n\nimport "testing"\n\nfunc TestG(t *testing.T) {\n\tt.Fatal("broken")\n}\n' > "$d/internal/a-b/ab_test.go"
mkdir -p "$d/test"
make_test 'internal/a/b:95 internal/a-b:95'
expect test_phony_with_test_dir nonzero 'broken'

# --- the reference test-race recipe in database.md ---
DB_REF=$root/skills/better-code-go/references/database.md
DB_MK=$work/database.mk
awk '
  /^## The guard$/ { sec = 1; next }
  sec && /^```make$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$DB_REF" > "$DB_MK"
[ -s "$DB_MK" ] || { echo "test-go-coverage: no Makefile block under '## The guard' in $DB_REF" >&2; exit 1; }

d=$work/reference-race
mkdir -p "$d/scripts" "$d/internal/store"
cp "$DB_MK" "$d/Makefile"
cp "$root/skills/better-code-go/templates/needs-env.sh" "$d/scripts/needs-env.sh"
printf 'module example.com/race\n\ngo 1.21\n' > "$d/go.mod"
printf 'package store\n\nfunc X() int { return 1 }\n' > "$d/internal/store/store.go"
printf '//go:build integration\n\npackage store\n\nimport "testing"\n\nfunc TestConcurrent(t *testing.T) {\n\tt.Fatal("race exposed")\n}\n' > "$d/internal/store/race_test.go"

# Without the build tag, [no test files] must fail rather than pass silently.
status=0
out=$(cd "$d" && env -u CI DATABASE_URL=postgres://test make -s test-race 2>&1) || status=$?
expect test_race_no_test_files_fails nonzero 'test-race: no concurrency tests ran'

# With an untagged unit test present, [no tests to run] must also fail.
printf 'package store\n\nimport "testing"\n\nfunc TestUnit(t *testing.T) {}\n' > "$d/internal/store/unit_test.go"
status=0
out=$(cd "$d" && env -u CI DATABASE_URL=postgres://test make -s test-race 2>&1) || status=$?
expect test_race_no_tests_to_run_fails nonzero 'test-race: no concurrency tests ran'

# With the integration build tag, the 20 failing concurrency runs are exposed.
status=0
out=$(cd "$d" && env -u CI DATABASE_URL=postgres://test make -s test-race GO_TEST_TAGS=-tags=integration 2>&1) || status=$?
expect test_race_with_tag_exposes_failure nonzero 'FAIL: TestConcurrent' 'race exposed'

# .PHONY keeps a test-race/ directory from skipping the gate.
mkdir -p "$d/test-race"
status=0
out=$(cd "$d" && env -u CI DATABASE_URL=postgres://test make -s test-race GO_TEST_TAGS=-tags=integration 2>&1) || status=$?
expect test_race_phony_with_dir nonzero 'FAIL: TestConcurrent'
rmdir "$d/test-race"

# Locally with DATABASE_URL unset, needs-env reports not run and exits 0.
status=0
out=$(cd "$d" && env -u CI -u DATABASE_URL make -s test-race GO_TEST_TAGS=-tags=integration 2>&1) || status=$?
expect test_race_unset_local_not_run 0 'test-race: not run:'

# With a passing concurrency test and the tag, test-race passes.
printf '//go:build integration\n\npackage store\n\nimport "testing"\n\nfunc TestConcurrent(t *testing.T) {}\n' > "$d/internal/store/race_test.go"
status=0
out=$(cd "$d" && env -u CI DATABASE_URL=postgres://test make -s test-race GO_TEST_TAGS=-tags=integration 2>&1) || status=$?
expect test_race_with_tag_passes 0 'ok'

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
profile coverage.out 90 10
profile coverage-critical-1.out 95 5
run_gate 'internal/x:95' 90
expect exact_floor 0 'total: 90 of 100 statements = 90.0% (minimum 90%)' 'internal/x (own tests): 95 of 100 statements = 95.0% (minimum 95%)'

# In a new repository a critical bar at or under the total minimum is no
# higher bar (an eval agent set 85 against 90).
for bar in 85 90; do
  gate "critical_not_above_total_$bar"
  profile coverage.out 100 0
  profile coverage-critical-1.out 100 0
  run_gate "internal/x:$bar" 90
  expect "critical_not_above_total_$bar" 1 "the critical bar for internal/x ($bar%) must be above the total minimum (90%)"
done

# A total of 100 leaves no higher bar: a critical bar must be 100 too.
gate critical_below_total_100
profile coverage.out 100 0
profile coverage-critical-1.out 100 0
run_gate 'internal/x:95' 100
expect critical_below_total_100 1 'the critical bar for internal/x (95%) must be above the total minimum (100%)'
gate critical_at_total_100
profile coverage.out 100 0
profile coverage-critical-1.out 100 0
run_gate 'internal/x:100' 100
expect critical_at_total_100 0 'internal/x (own tests): 100 of 100 statements = 100.0% (minimum 100%)'
expect_absent critical_at_total_100 'must be above'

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

# --- new code in an adopted repository (COVERAGE_BASELINE) ---

# files_profile FILE "path covered missed"...: a profile with a covered and an
# uncovered block per source file.
files_profile() {
  f=$1
  shift
  {
    echo 'mode: atomic'
    for spec in "$@"; do
      set -- $spec
      [ "$2" -eq 0 ] || echo "example.com/m/$1:1.1,2.2 $2 1"
      [ "$3" -eq 0 ] || echo "example.com/m/$1:3.1,4.2 $3 0"
    done
  } > "$d/$f"
}

# run_base CRITICAL [MIN] [ARG]: runs the gate in $d with the baseline in
# $d/scripts/coverage-baseline.txt. The scratch directory has no .git: the
# check needs no history.
run_base() {
  status=0
  out=$(cd "$d" && COVERAGE_MIN=${2:-0} CRITICAL="$1" COVERAGE_BASELINE=scripts/coverage-baseline.txt \
    sh scripts/coverage-gate.sh ${3:-} 2>&1) || status=$?
}

# adopted NAME BASELINE_LINE...: a gate whose legacy code is half covered,
# with a critical package below the total (allowed when adopting).
adopted() {
  gate "$1"
  shift
  profile coverage-critical-1.out 30 70
  printf '%s\n' '# baseline' "$@" > "$d/scripts/coverage-baseline.txt"
}

adopted baseline_missing
rm "$d/scripts/coverage-baseline.txt"
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30'
expect baseline_missing 1 'COVERAGE_BASELINE scripts/coverage-baseline.txt not found'

# The first --write-baseline records legacy code as it stands, below 80% too,
# and the next normal run passes against it.
adopted baseline_created
rm "$d/scripts/coverage-baseline.txt"
files_profile coverage.out 'old.go 1 9' 'legacy/b.go 0 4'
run_base 'internal/x:30' 0 --write-baseline
expect baseline_created 0 'wrote scripts/coverage-baseline.txt'
got=$(grep -v '^#' "$d/scripts/coverage-baseline.txt")
want=$(printf '%s\n' 'example.com/m/legacy/b.go 4 4' 'example.com/m/old.go 9 10')
[ "$got" = "$want" ] && pass baseline_created_content || fail baseline_created_content "got: $got"
run_base 'internal/x:30'
expect baseline_created_then_passes 0 'new code: 0 files not in scripts/coverage-baseline.txt, 0 failed'

# A committed baseline that was deleted is not a first write: recording every
# file as it stands would accept the untested new.go. Without the commit (a
# first adoption inside a git repository) the write goes ahead.
commit_all() {
  git -C "$d" init -q
  git -C "$d" add -A
  git -C "$d" -c user.name=t -c user.email=t@invalid -c commit.gpgsign=false commit -qm base
}
adopted baseline_deleted 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'new.go 0 10'
commit_all
rm "$d/scripts/coverage-baseline.txt"
run_base 'internal/x:30' 0 --write-baseline
expect baseline_deleted 1 'scripts/coverage-baseline.txt is committed but missing' 'git checkout -- scripts/coverage-baseline.txt'
[ ! -e "$d/scripts/coverage-baseline.txt" ] && pass baseline_deleted_absent || fail baseline_deleted_absent "baseline created"

adopted baseline_first_in_git
rm "$d/scripts/coverage-baseline.txt"
files_profile coverage.out 'old.go 5 5'
commit_all
run_base 'internal/x:30' 0 --write-baseline
expect baseline_first_in_git 0 'wrote scripts/coverage-baseline.txt'

adopted baseline_malformed 'example.com/m/old.go five 10'
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30'
expect baseline_malformed nonzero 'line 2 is malformed'

adopted baseline_impossible 'example.com/m/old.go 11 10'
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30'
expect baseline_impossible nonzero 'line 2 is malformed'

adopted baseline_duplicate 'example.com/m/old.go 5 10' 'example.com/m/old.go 9 10'
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30'
expect baseline_duplicate nonzero 'line 3 lists example.com/m/old.go again (first on line 2)'

adopted baseline_duplicate_exempt 'example.com/m/old.go 5 10' 'exempt example.com/m/old.go generated'
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30'
expect baseline_duplicate_exempt nonzero 'line 3 lists example.com/m/old.go again'

# A broken profile writes nothing: neither a first baseline nor a rewrite.
for kind in empty malformed; do
  adopted "write_${kind}_profile_new"
  rm "$d/scripts/coverage-baseline.txt"
  if [ "$kind" = empty ]; then echo 'mode: atomic' > "$d/coverage.out"; else printf 'mode: atomic\ngarbage line\n' > "$d/coverage.out"; fi
  run_base 'internal/x:30' 0 --write-baseline
  expect "write_${kind}_profile_new" 1 'nothing checked or written'
  [ ! -e "$d/scripts/coverage-baseline.txt" ] && pass "write_${kind}_profile_new_absent" || fail "write_${kind}_profile_new_absent" "baseline created"

  adopted "write_${kind}_profile_existing" 'example.com/m/old.go 5 10'
  if [ "$kind" = empty ]; then echo 'mode: atomic' > "$d/coverage.out"; else printf 'mode: atomic\ngarbage line\n' > "$d/coverage.out"; fi
  before=$(cat "$d/scripts/coverage-baseline.txt")
  run_base 'internal/x:30' 0 --write-baseline
  expect "write_${kind}_profile_existing" 1 'nothing checked or written'
  [ "$(cat "$d/scripts/coverage-baseline.txt")" = "$before" ] && pass "write_${kind}_profile_existing_kept" || fail "write_${kind}_profile_existing_kept" "baseline changed"
  run_base 'internal/x:30'
  expect "check_${kind}_profile" 1 'nothing checked or written'
done

adopted exempt_needs_reason 'exempt example.com/m/new.go'
files_profile coverage.out 'new.go 5 5'
run_base 'internal/x:30'
expect exempt_needs_reason nonzero 'line 2 is malformed'

adopted legacy_unchanged 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5'
run_base 'internal/x:30' 50
expect legacy_unchanged 0 'new code: 0 files not in scripts/coverage-baseline.txt, 0 failed' 'internal/x (own tests): 30 of 100'

adopted new_file_untested 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'requester/probe_untested.go 0 121'
run_base 'internal/x:30'
expect new_file_untested 1 'FAIL: example.com/m/requester/probe_untested.go is new code and its coverage is 0 of 121 statements = 0.0%, below the 80% minimum for new code'
expect_absent new_file_untested 'old.go'

adopted new_file_at_minimum 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'new.go 8 2'
run_base 'internal/x:30'
expect new_file_at_minimum 0 'new code: 1 files not in scripts/coverage-baseline.txt, 0 failed'

adopted new_file_own_minimum 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'new.go 8 2'
status=0
out=$(cd "$d" && NEW_CODE_MIN=90 COVERAGE_MIN=0 CRITICAL=internal/x:30 COVERAGE_BASELINE=scripts/coverage-baseline.txt \
  sh scripts/coverage-gate.sh 2>&1) || status=$?
expect new_file_own_minimum 1 'coverage is 8 of 10 statements = 80.0%, below the 90% minimum'

adopted edit_adds_untested 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 9 6'
run_base 'internal/x:30'
expect edit_adds_untested 1 'FAIL: example.com/m/old.go new code coverage: 6 of 15 statements uncovered, above the 5 in the adopted baseline'

adopted edit_tested 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 9 4'
run_base 'internal/x:30'
expect edit_tested 0 'new code: 0 files not in'

adopted exempt_file 'example.com/m/old.go 5 10' 'exempt example.com/m/gen.go generated by stringer'
files_profile coverage.out 'old.go 5 5' 'gen.go 0 50'
run_base 'internal/x:30'
expect exempt_file 0 'new code: 0 files not in'

# Both checks report: a new-code failure does not hide the total's.
adopted both_reported 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'new.go 0 10'
run_base 'internal/x:30' 50
expect both_reported 1 'FAIL: example.com/m/new.go is new code' 'FAIL: total coverage is below 50%'

adopted write_baseline 'exempt example.com/m/gen.go generated' 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 8 2' 'new.go 9 1' 'gen.go 0 50'
run_base 'internal/x:30' 0 --write-baseline
expect write_baseline 0 'wrote scripts/coverage-baseline.txt'
got=$(grep -v '^#' "$d/scripts/coverage-baseline.txt")
want=$(printf '%s\n' 'exempt example.com/m/gen.go generated' 'example.com/m/new.go 1 10' 'example.com/m/old.go 2 10')
[ "$got" = "$want" ] && pass write_baseline_content || fail write_baseline_content "got: $got"

adopted write_refuses_failing 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 4 6'
run_base 'internal/x:30' 0 --write-baseline
expect write_refuses_failing 1 'not rewritten'
grep -q 'example.com/m/old.go 5 10' "$d/scripts/coverage-baseline.txt" && pass write_refuses_keeps_file || fail write_refuses_keeps_file "baseline changed"

# A rewrite cannot absorb an untested new file either.
adopted write_refuses_new_file 'example.com/m/old.go 5 10'
files_profile coverage.out 'old.go 5 5' 'new.go 0 10'
before=$(cat "$d/scripts/coverage-baseline.txt")
run_base 'internal/x:30' 0 --write-baseline
expect write_refuses_new_file 1 'not rewritten'
[ "$(cat "$d/scripts/coverage-baseline.txt")" = "$before" ] && pass write_refuses_new_file_kept || fail write_refuses_new_file_kept "baseline changed"
leftover=$(ls "$d/scripts" | grep -v '^coverage-gate.sh$' | grep -v '^coverage-baseline.txt$' || true)
[ -z "$leftover" ] && pass write_leaves_no_temp || fail write_leaves_no_temp "left: $leftover"

gate write_needs_baseline
profile coverage.out 1 0
status=0
out=$(cd "$d" && CRITICAL=internal/x:95 sh scripts/coverage-gate.sh --write-baseline 2>&1) || status=$?
expect write_needs_baseline 1 '--write-baseline needs COVERAGE_BASELINE'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
