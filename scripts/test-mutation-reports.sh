#!/bin/sh
# Tests for the mutation reporters: skills/better-code-typescript/templates/
# mutation-report.mjs, skills/better-code-java/templates/mutation-report.sh and
# skills/better-code-rust/templates/mutation-report.sh. Each case runs the real
# reporter in a fresh directory and prints PASS or FAIL; exits 1 if any failed.
#
# The mutation tools themselves are doubles:
#   - Stryker: none needed; the Node reporter reads a prepared
#     reports/mutation/mutation.json, and the fixture's npm script chain is run
#     with a `stryker` double that fails, to show stale output cannot pass.
#   - PIT: an executable ./mvnw that writes $PIT_CSV (if set) to
#     target/pit-reports/mutations.csv and exits $PIT_STATUS.
#   - cargo-mutants: a PATH-local `cargo` that answers `cargo mutants
#     --version`, copies $MUTANTS_OUT (if set) to mutants.out and exits
#     $MUTANTS_STATUS.
# Needs node and jq; a missing one fails. Run from anywhere:
#   sh scripts/test-mutation-reports.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
TS=$root/skills/better-code-typescript/templates/mutation-report.mjs
JAVA=$root/skills/better-code-java/templates/mutation-report.sh
RUST=$root/skills/better-code-rust/templates/mutation-report.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/test-mutation-reports.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

for tool in node jq; do
  command -v "$tool" > /dev/null 2>&1 || { echo "test-mutation-reports: $tool not found" >&2; exit 1; }
done

# expect CASE STATUS SUBSTRING...: the last run exited STATUS and its output
# (stdout and stderr) has every SUBSTRING.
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

# --- StrykerJS (TypeScript) ---

# stryker NAME JSON: a project in $d whose report holds JSON (no file when JSON
# is "-"), then runs the reporter.
stryker() {
  d=$work/ts-$1
  mkdir -p "$d/reports/mutation"
  [ "$2" = - ] || printf '%s\n' "$2" > "$d/reports/mutation/mutation.json"
  status=0
  out=$(cd "$d" && node "$TS" 2>&1) || status=$?
}

# mutant STATUS [LINE]: one Stryker mutant as JSON.
mutant() {
  printf '{"id":"%s","mutatorName":"EqualityOperator","status":"%s","location":{"start":{"line":%s,"column":1},"end":{"line":%s,"column":2}}}' \
    "${2:-1}" "$1" "${2:-1}" "${2:-1}"
}

stryker ts_killed "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed)]}}}"
expect ts_killed 0 'score: 1 of 1 killed'

stryker ts_survived "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed 3),$(mutant Survived 7)]}}}"
expect ts_survived 0 'score: 1 of 2 killed' 'src/a.ts:7 EqualityOperator (Survived)'

stryker ts_timeout "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Timeout)]}}}"
expect ts_timeout 0 'score: 1 of 1 killed'

stryker ts_survived_and_uncovered "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Survived 2),$(mutant NoCoverage 9)]}}}"
expect ts_survived_and_uncovered 0 'score: 0 of 2 killed' 'src/a.ts:2 EqualityOperator (Survived)' 'src/a.ts:9 EqualityOperator (NoCoverage)'

stryker ts_uncovered_only "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant NoCoverage)]}}}"
expect ts_uncovered_only 1 'no mutant was tested'

stryker ts_errors_only "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant CompileError),$(mutant RuntimeError 2)]}}}"
expect ts_errors_only 1 'no mutant was tested'

stryker ts_empty '{"files":{}}'
expect ts_empty 1 'no mutant was tested'

stryker ts_missing -
expect ts_missing 1 'reports/mutation/mutation.json not found'

stryker ts_malformed '{"files": {'
expect ts_malformed 1 'mutation: reports/mutation/mutation.json is not valid JSON'

stryker ts_no_files '{"schemaVersion":"2"}'
expect ts_no_files 1 'mutation: reports/mutation/mutation.json has no "files" object'

stryker ts_unknown_status "{\"files\":{\"src/a.ts\":{\"mutants\":[$(mutant Killed),$(mutant Exploded 4)]}}}"
expect ts_unknown_status 1 'mutation: src/a.ts:4 has unknown status "Exploded"'

# The npm script deletes the old report first and stops when Stryker fails, so
# a report from an earlier good run cannot pass a failed one.
d=$work/ts-stale
mkdir -p "$d/reports/mutation" "$d/scripts" "$d/node_modules/.bin"
printf '{"files":{"src/a.ts":{"mutants":[%s]}}}\n' "$(mutant Killed)" > "$d/reports/mutation/mutation.json"
cp "$TS" "$d/scripts/mutation-report.mjs"
printf '#!/bin/sh\necho "stryker double: failing" >&2\nexit 1\n' > "$d/node_modules/.bin/stryker"
chmod +x "$d/node_modules/.bin/stryker"
script=$(cd "$root/evals/better-code-typescript/fixtures/booking" && node -p 'require("./package.json").scripts.mutation')
status=0
out=$(cd "$d" && PATH="$d/node_modules/.bin:$PATH" sh -c "$script" 2>&1) || status=$?
if [ "$status" -ne 0 ] && [ ! -e "$d/reports/mutation/mutation.json" ]; then
  case $out in *score:*) fail ts_stale_report "a score was printed: $out" ;; *) pass ts_stale_report ;; esac
else
  fail ts_stale_report "exit $status; output: $out"
fi

# --- PIT (Java) ---

# pit NAME STATUS [CSV]: a project in $d with a ./mvnw double that writes CSV
# (printf format; no file when absent) and exits STATUS, then runs the reporter.
pit() {
  d=$work/java-$1
  mkdir -p "$d/scripts"
  cp "$JAVA" "$d/scripts/mutation-report.sh"
  cat > "$d/mvnw" <<'SH'
#!/bin/sh
# ./mvnw double: records its arguments, writes the prepared CSV, exits as told.
printf '%s\n' "$*" > mvnw.args
if [ -n "${PIT_CSV+x}" ]; then
  mkdir -p target/pit-reports
  printf '%b' "$PIT_CSV" > target/pit-reports/mutations.csv
fi
exit "${PIT_STATUS:-0}"
SH
  chmod +x "$d/mvnw"
  status=0
  if [ $# -ge 3 ]; then
    out=$(cd "$d" && PIT_STATUS=$2 PIT_CSV=$3 sh scripts/mutation-report.sh 2>&1) || status=$?
  else
    out=$(cd "$d" && PIT_STATUS=$2 sh scripts/mutation-report.sh 2>&1) || status=$?
  fi
}

row() { printf 'Example.java,app.Example,org.pitest.mutationtest.engine.gregor.mutators.%s,method,%s,%s,%s\\n' "$1" "$2" "$3" "${4:-}"; }

# The reproducer: only an uncovered mutant, which no test ran against.
pit pit_uncovered_only 0 'Example.java,app.Example,Mutator,method,42,NO_COVERAGE,\n'
expect pit_uncovered_only 1 'no mutant was tested'

pit pit_killed 0 "$(row ConditionalsBoundaryMutator 3 KILLED app.ExampleTest)"
expect pit_killed 0 'mutation: 1 killed, 0 survived, 0 timed out, 0 not covered, 0 errored; 1 of 1 tested'
case $(cat "$d/mvnw.args") in
  *org.pitest:pitest-maven:mutationCoverage*) pass pit_runs_pitest ;;
  *) fail pit_runs_pitest "mvnw args: $(cat "$d/mvnw.args")" ;;
esac

pit pit_survived 0 "$(row ConditionalsBoundaryMutator 3 KILLED t)$(row NegateConditionalsMutator 8 SURVIVED)"
expect pit_survived 0 '1 killed, 1 survived' '  SURVIVED app.Example.method line 8 (NegateConditionalsMutator)'

pit pit_timeout_only 0 "$(row MathMutator 5 TIMED_OUT)"
expect pit_timeout_only 0 '0 killed, 0 survived, 1 timed out, 0 not covered, 0 errored; 1 of 1 tested'

pit pit_survived_and_uncovered 0 "$(row MathMutator 5 SURVIVED)$(row MathMutator 6 NO_COVERAGE)"
expect pit_survived_and_uncovered 0 '1 of 2 tested' '  SURVIVED app.Example.method line 5' '  NO_COVERAGE app.Example.method line 6'

pit pit_errors_only 0 "$(row MathMutator 5 RUN_ERROR)$(row MathMutator 6 MEMORY_ERROR)$(row MathMutator 7 NON_VIABLE)"
expect pit_errors_only 1 'no mutant was tested'

pit pit_empty 0 ''
expect pit_empty 1 'no mutant was tested'

pit pit_missing 0
expect pit_missing 1 'no target/pit-reports/mutations.csv'

pit pit_failed 1 "$(row MathMutator 5 KILLED t)"
expect pit_failed 1 'PIT failed'

pit pit_malformed_row 0 "$(row MathMutator 5 KILLED t)Example.java,app.Example\n"
expect pit_malformed_row 1 'malformed row 2'

pit pit_bad_line 0 'Example.java,app.Example,Mutator,method,x,KILLED,t\n'
expect pit_bad_line 1 'malformed row 1'

pit pit_unknown_status 0 "$(row MathMutator 5 KILLED t)$(row MathMutator 6 EXPLODED)"
expect pit_unknown_status 1 'unknown status EXPLODED in row 2'

# A report left by an earlier good run: PIT fails this time and writes nothing.
d=$work/java-stale
mkdir -p "$d/scripts" "$d/target/pit-reports"
cp "$JAVA" "$d/scripts/mutation-report.sh"
printf 'Example.java,app.Example,M,method,1,KILLED,t\n' > "$d/target/pit-reports/mutations.csv"
printf '#!/bin/sh\nexit 0\n' > "$d/mvnw"
chmod +x "$d/mvnw"
status=0
out=$(cd "$d" && sh scripts/mutation-report.sh 2>&1) || status=$?
expect pit_stale_report 1 'no target/pit-reports/mutations.csv'

d=$work/java-no-mvnw
mkdir -p "$d/scripts"
cp "$JAVA" "$d/scripts/mutation-report.sh"
status=0
out=$(cd "$d" && sh scripts/mutation-report.sh 2>&1) || status=$?
expect pit_no_mvnw 1 './mvnw not found'

# --- cargo-mutants (Rust) ---

mkdir -p "$work/cargo-bin"
cat > "$work/cargo-bin/cargo" <<'SH'
#!/bin/sh
# cargo double: `cargo mutants --version`, and `cargo mutants ...`, which copies
# $MUTANTS_OUT to mutants.out and exits $MUTANTS_STATUS.
[ "$1" = mutants ] || { echo "cargo double: only 'cargo mutants' is supported" >&2; exit 101; }
shift
if [ "${1:-}" = --version ]; then
  [ -z "${MUTANTS_MISSING:-}" ] || { echo "error: no such command: mutants" >&2; exit 101; }
  echo "cargo-mutants 27.1.0"
  exit 0
fi
printf '%s\n' "$*" > cargo.args
[ -z "${MUTANTS_OUT:-}" ] || cp -R "$MUTANTS_OUT" mutants.out
exit "${MUTANTS_STATUS:-0}"
SH
chmod +x "$work/cargo-bin/cargo"

# outcomes NAME BASELINE CAUGHT MISSED TIMEOUT UNVIABLE: a mutants.out in
# $work/out-NAME, with missed.txt and timeout.txt.
outcomes() {
  o=$work/out-$1
  mkdir -p "$o"
  printf '{"outcomes":[{"scenario":"Baseline","summary":"%s"}],"total_mutants":%s,"caught":%s,"missed":%s,"timeout":%s,"unviable":%s}\n' \
    "$2" $(($3 + $4 + $5 + $6)) "$3" "$4" "$5" "$6" > "$o/outcomes.json"
  : > "$o/missed.txt"
  : > "$o/timeout.txt"
  [ "$4" -eq 0 ] || echo 'src/booking.rs:12:5: replace < with <= in overlaps' > "$o/missed.txt"
  [ "$5" -eq 0 ] || echo 'src/booking.rs:30:9: replace += with -= in total' > "$o/timeout.txt"
}

# mutants NAME STATUS [OUT]: runs the reporter in a fresh $d with the cargo
# double; OUT is a prepared mutants.out folder.
mutants() {
  d=$work/rust-$1
  mkdir -p "$d/scripts"
  cp "$RUST" "$d/scripts/mutation-report.sh"
  status=0
  out=$(cd "$d" && PATH="$work/cargo-bin:$PATH" MUTANTS_STATUS=$2 MUTANTS_OUT=${3:-} sh scripts/mutation-report.sh 2>&1) || status=$?
}

outcomes caught Success 3 0 0 1
mutants rust_caught 0 "$o"
expect rust_caught 0 'mutation: 3 caught, 0 missed, 0 timed out of 3 tested (1 unviable, not counted)'

outcomes missed Success 2 1 0 0
mutants rust_missed 2 "$o"
expect rust_missed 0 '2 caught, 1 missed' '  src/booking.rs:12:5: replace < with <= in overlaps'

outcomes timeout Success 0 0 1 0
mutants rust_timeout 3 "$o"
expect rust_timeout 0 '0 caught, 0 missed, 1 timed out of 1 tested' '  src/booking.rs:30:9: replace += with -= in total'

outcomes unviable_only Success 0 0 0 4
mutants rust_unviable_only 0 "$o"
expect rust_unviable_only 1 'no mutant was tested'

outcomes baseline_failed Failure 0 0 0 0
mutants rust_baseline_failed 4 "$o"
expect rust_baseline_failed 1 'the baseline tests did not pass (baseline: Failure)'

outcomes tool_failed Success 3 0 0 0
mutants rust_tool_failed 1 "$o"
expect rust_tool_failed 1 'cargo mutants exited 1'

mutants rust_missing 0
expect rust_missing 1 'no mutant was tested'

mutants rust_missing_after_failure 1
expect rust_missing_after_failure 1 'cargo mutants exited 1 and wrote no mutants.out/outcomes.json'

o=$work/out-malformed
mkdir -p "$o"
printf '{"outcomes": [' > "$o/outcomes.json"
mutants rust_malformed 0 "$o"
expect rust_malformed 1 'mutants.out/outcomes.json is not valid JSON'

o=$work/out-no-counts
mkdir -p "$o"
printf '{"outcomes":[{"scenario":"Baseline","summary":"Success"}]}\n' > "$o/outcomes.json"
mutants rust_no_counts 0 "$o"
expect rust_no_counts 1 'mutants.out/outcomes.json lacks numeric caught, missed, timeout and unviable counts'

# A mutants.out left by an earlier good run: the tool fails this time and
# writes nothing.
outcomes stale Success 3 0 0 0
d=$work/rust-stale
mkdir -p "$d/scripts"
cp "$RUST" "$d/scripts/mutation-report.sh"
cp -R "$o" "$d/mutants.out"
status=0
out=$(cd "$d" && PATH="$work/cargo-bin:$PATH" MUTANTS_STATUS=1 sh scripts/mutation-report.sh 2>&1) || status=$?
expect rust_stale_output 1 'cargo mutants exited 1 and wrote no mutants.out/outcomes.json'

d=$work/rust-no-tool
mkdir -p "$d/scripts"
cp "$RUST" "$d/scripts/mutation-report.sh"
status=0
out=$(cd "$d" && PATH="$work/cargo-bin:$PATH" MUTANTS_MISSING=1 sh scripts/mutation-report.sh 2>&1) || status=$?
expect rust_tool_missing 1 'cargo-mutants not installed'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
