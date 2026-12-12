#!/bin/sh
# Tests for skills/better-code-java/templates/coverage-critical.sh and
# skills/better-code-rust/templates/coverage-critical.sh. Each case runs the
# shipped gate in a fresh directory with a double for the build tool, and
# prints PASS or FAIL. Exits 1 if any case failed.
#
#   - ./mvnw double: checks the arguments the gate must pass (verify, JaCoCo's
#     haltOnFailure off, -Dtest=NONE or -DskipITs for a side the selection does
#     not name), fails if a .exec file from an earlier run is still there,
#     records its arguments, and writes the jacoco.csv that mvnw.scenarios
#     names for the selection (none for "-"), exiting with its status.
#   - cargo double (on PATH): answers `cargo llvm-cov --version`, checks the
#     JSON summary arguments, records them, and writes the llvm-cov JSON that
#     cargo.scenarios names for the selection (none for "-"), exiting with its
#     status.
# Needs jq (the Rust gate does); a missing one fails. Run from anywhere:
#   sh scripts/test-jvm-rust-coverage.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
JAVA=$root/skills/better-code-java/templates/coverage-critical.sh
RUST=$root/skills/better-code-rust/templates/coverage-critical.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/test-jvm-rust-coverage.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

command -v jq > /dev/null 2>&1 || { echo "test-jvm-rust-coverage: jq not found" >&2; exit 1; }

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

# --- Java: JaCoCo through Maven ---

cat > "$work/mvnw" <<'SH'
#!/bin/sh
# ./mvnw double for coverage-critical.sh: see scripts/test-jvm-rust-coverage.sh.
fail() { echo "mvnw double: $*" >&2; exit 97; }
case " $* " in *" verify "*) ;; *) fail "no verify goal: $*" ;; esac
case " $* " in *" -Djacoco.haltOnFailure=false "*) ;; *) fail "JaCoCo's haltOnFailure is not off" ;; esac
sel=
for a in "$@"; do
  case $a in -Dtest=NONE | -DskipITs) ;; -Dtest=* | -Dit.test=*) sel="$sel${sel:+ }$a" ;; esac
done
case " $* " in *" -Dtest="*) ;; *) fail "no -Dtest (a selection or NONE)" ;; esac
case " $* " in *" -Dit.test="*) ;; *" -DskipITs "*) ;; *) fail "no -Dit.test and no -DskipITs" ;; esac
for e in target/*.exec; do [ ! -e "$e" ] || fail "stale $e from an earlier run"; done
printf '%s\n' "$sel" >> mvnw.log
line=$(awk -F'|' -v s="$sel" '$1 == s' mvnw.scenarios)
[ -n "$line" ] || fail "no scenario for selection '$sel'"
st=$(echo "$line" | cut -d'|' -f2)
csv=$(echo "$line" | cut -d'|' -f3)
mkdir -p target/site/jacoco
touch target/jacoco.exec
[ "$csv" = - ] || cp "$csv" target/site/jacoco/jacoco.csv
exit "$st"
SH
chmod +x "$work/mvnw"

# jproject NAME LIST: a project in $d with the gate, the double and LIST as
# scripts/coverage-critical.txt. Cases add CSVs and mvnw.scenarios lines.
jproject() {
  d=$work/java-$1
  mkdir -p "$d/scripts"
  cp "$JAVA" "$d/scripts/coverage-critical.sh"
  cp "$work/mvnw" "$d/mvnw"
  printf '%b' "$2" > "$d/scripts/coverage-critical.txt"
  : > "$d/mvnw.scenarios"
}

# jcsv FILE ROW...: a jacoco.csv in $d/FILE; each ROW is
# "PACKAGE CLASS LINE_MISSED LINE_COVERED".
jcsv() {
  f=$d/$1
  shift
  echo 'GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,COMPLEXITY_MISSED,COMPLEXITY_COVERED,METHOD_MISSED,METHOD_COVERED' > "$f"
  for r in "$@"; do
    set -- $r
    echo "app,$1,$2,0,0,0,0,$3,$4,0,0,0,0" >> "$f"
  done
}

# scenario SELECTION STATUS CSV: what the double does for SELECTION.
jscenario() { printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$d/mvnw.scenarios"; }

jgate() {
  status=0
  out=$(cd "$d" && sh "${1:-scripts/coverage-critical.sh}" 2>&1) || status=$?
}

jproject at_floor 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 5 95'
jscenario -Dtest=TimeSlotTest 0 slot.csv
jgate
expect java_at_floor 0 'coverage-critical: com.ex.TimeSlot 95.0% (min 95) ok'

sed 's/covered \* 100 >= want \* total/covered * 100 > want * total/' "$d/scripts/coverage-critical.sh" > "$d/scripts/broken.sh"
if cmp -s "$d/scripts/coverage-critical.sh" "$d/scripts/broken.sh"; then
  fail java_broken_comparison_detected "the comparison in the gate was not found to break"
else
  jgate scripts/broken.sh
  expect java_broken_comparison_detected 1 'is below its minimum 95'
fi

jproject below_floor 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 6 94'
jscenario -Dtest=TimeSlotTest 0 slot.csv
jgate
expect java_below_floor 1 'com.ex.TimeSlot 94.0% is below its minimum 95'

# 2374 of 2500 lines is 94.96%, which a one-decimal figure rounds to 95.0.
jproject below_floor_rounding 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 126 2374'
jscenario -Dtest=TimeSlotTest 0 slot.csv
jgate
expect java_below_floor_rounding 1 'is below its minimum 95'

# Nested classes count toward the class; a class that only shares the prefix
# does not.
jproject nested_classes 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 1 9' 'com.ex TimeSlot.Builder 0 10' 'com.ex TimeSlotHelper 100 0'
jscenario -Dtest=TimeSlotTest 0 slot.csv
jgate
expect java_nested_classes 0 'com.ex.TimeSlot 95.0% (min 95) ok'

jproject integration_side 'com.ex.Repo 90 -Dit.test=RepoIT\n'
jcsv repo.csv 'com.ex Repo 1 9'
jscenario -Dit.test=RepoIT 0 repo.csv
jgate
expect java_integration_side 0 'com.ex.Repo 90.0% (min 90) ok'

jproject missing_list ''
rm "$d/scripts/coverage-critical.txt"
jgate
expect java_missing_list 1 'scripts/coverage-critical.txt not found'

jproject empty_list '# no classes yet\n\n'
jgate
expect java_empty_list 1 'lists no classes'

jproject no_minimum 'com.ex.TimeSlot\n'
jgate
expect java_no_minimum 1 'com.ex.TimeSlot has no minimum'

jproject bad_minimum 'com.ex.TimeSlot high -Dtest=TimeSlotTest\n'
jgate
expect java_bad_minimum 1 'com.ex.TimeSlot: minimum high is not a number'

jproject no_match 'com.ex.Nope 95 -Dtest=NopeTest\n'
jcsv slot.csv 'com.ex TimeSlot 0 10'
jscenario -Dtest=NopeTest 0 slot.csv
jgate
expect java_no_match 1 'com.ex.Nope matched no class in the report'

jproject no_lines 'com.ex.Empty 95 -Dtest=EmptyTest\n'
jcsv slot.csv 'com.ex Empty 0 0'
jscenario -Dtest=EmptyTest 0 slot.csv
jgate
expect java_no_lines 1 'com.ex.Empty has no lines to measure'

jproject failed_tests 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 0 10'
jscenario -Dtest=TimeSlotTest 1 slot.csv
jgate
expect java_failed_tests 1 'com.ex.TimeSlot: its tests failed'

jproject missing_report 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jscenario -Dtest=TimeSlotTest 0 -
jgate
expect java_missing_report 1 'com.ex.TimeSlot: no target/site/jacoco/jacoco.csv'

# A report and .exec file from an earlier run are deleted before each run, so
# they cannot supply a score when this run writes none.
jproject stale_report 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
mkdir -p "$d/target/site/jacoco"
jcsv target/site/jacoco/jacoco.csv 'com.ex TimeSlot 0 10'
touch "$d/target/jacoco.exec"
jscenario -Dtest=TimeSlotTest 0 -
jgate
expect java_stale_report 1 'com.ex.TimeSlot: no target/site/jacoco/jacoco.csv'

# Each class is measured from its own selection only, and the first failure
# survives a later success.
jproject first_failure_survives 'com.ex.Low 95 -Dtest=LowTest\ncom.ex.High 95 -Dtest=HighTest\n'
jcsv low.csv 'com.ex Low 5 5' 'com.ex High 0 10'
jcsv high.csv 'com.ex Low 0 10' 'com.ex High 0 10'
jscenario -Dtest=LowTest 0 low.csv
jscenario -Dtest=HighTest 0 high.csv
jgate
expect java_first_failure_survives 1 'com.ex.Low 50.0% is below its minimum 95' 'com.ex.High 100.0% (min 95) ok'
if [ "$(cat "$d/mvnw.log")" = "$(printf -- '-Dtest=LowTest\n-Dtest=HighTest')" ]; then
  pass java_own_selection_only
else
  fail java_own_selection_only "selections seen: $(cat "$d/mvnw.log")"
fi

# A last line without a newline is still an entry: alone, and after an entry
# that passed (its failure must not be lost).
jproject final_line_no_newline 'com.ex.Low 95 -Dtest=LowTest'
jcsv low.csv 'com.ex Low 5 5'
jscenario -Dtest=LowTest 0 low.csv
jgate
expect java_final_line_no_newline 1 'com.ex.Low 50.0% is below its minimum 95'

jproject final_line_after_pass 'com.ex.High 95 -Dtest=HighTest\ncom.ex.Low 95 -Dtest=LowTest'
jcsv high.csv 'com.ex High 0 10'
jcsv low.csv 'com.ex Low 5 5'
jscenario -Dtest=HighTest 0 high.csv
jscenario -Dtest=LowTest 0 low.csv
jgate
expect java_final_line_after_pass 1 'com.ex.High 100.0% (min 95) ok' 'com.ex.Low 50.0% is below its minimum 95'

jproject final_line_passes 'com.ex.High 95 -Dtest=HighTest'
jcsv high.csv 'com.ex High 0 10'
jscenario -Dtest=HighTest 0 high.csv
jgate
expect java_final_line_passes 0 'com.ex.High 100.0% (min 95) ok'

# An empty -Dtest= or -Dit.test= runs every test, and a selection that names
# neither side runs nothing it can measure: both are refused before Maven runs.
for c in 'empty_unit_selection|-Dtest=|-Dtest= has no value' \
  'empty_it_selection|-Dit.test=|-Dit.test= has no value' \
  'empty_beside_named|-Dtest=TimeSlotTest -Dit.test=|-Dit.test= has no value' \
  'no_selection||has no test selection' \
  'other_flags_only|-Pfast|has no test selection'; do
  name=${c%%|*}
  rest=${c#*|}
  sel=${rest%%|*}
  msg=${rest#*|}
  jproject "$name" "com.ex.TimeSlot 95 $sel\n"
  jgate
  expect "java_$name" 1 "$msg"
  if [ -s "$d/mvnw.log" ]; then
    fail "java_${name}_no_run" "Maven ran: $(cat "$d/mvnw.log")"
  else
    pass "java_${name}_no_run"
  fi
done

# A surefire pattern reaches Maven as written, not expanded against files.
jproject pattern_not_globbed 'com.ex.TimeSlot 95 -Dtest=*Test\n'
touch "$d/-Dtest=TimeSlotTest"
jcsv slot.csv 'com.ex TimeSlot 0 10'
jscenario '-Dtest=*Test' 0 slot.csv
jgate
expect java_pattern_not_globbed 0 'com.ex.TimeSlot 100.0% (min 95) ok'

# A matching row with a missing or non-numeric line count fails; a bad row
# for another class does not matter.
for c in 'missing_line_missed|com.ex,TimeSlot,0,0,0,0,,10' \
  'missing_line_covered|com.ex,TimeSlot,0,0,0,0,0,' \
  'short_row|com.ex,TimeSlot,0,0,0,0' \
  'text_line_count|com.ex,TimeSlot,0,0,0,0,0,ten' \
  'negative_line_count|com.ex,TimeSlot,0,0,0,0,-5,10' \
  'fractional_line_count|com.ex,TimeSlot,0,0,0,0,0.5,10'; do
  name=${c%%|*}
  row=${c#*|}
  jproject "$name" 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
  jcsv slot.csv 'com.ex TimeSlot.Builder 0 10'
  echo "app,$row" >> "$d/slot.csv"
  jscenario -Dtest=TimeSlotTest 0 slot.csv
  jgate
  expect "java_$name" 1 'com.ex.TimeSlot: the report'"'"'s line counts for com.ex.TimeSlot are missing or invalid'
done

jproject bad_row_other_class 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
jcsv slot.csv 'com.ex TimeSlot 0 10'
echo 'app,com.ex,Other,0,0,0,0,,x' >> "$d/slot.csv"
jscenario -Dtest=TimeSlotTest 0 slot.csv
jgate
expect java_bad_row_other_class 0 'com.ex.TimeSlot 100.0% (min 95) ok'

jproject no_mvnw 'com.ex.TimeSlot 95 -Dtest=TimeSlotTest\n'
rm "$d/mvnw"
jgate
expect java_no_mvnw 1 './mvnw not found'

# --- Rust: cargo llvm-cov ---

mkdir -p "$work/cargo-bin"
cat > "$work/cargo-bin/cargo" <<'SH'
#!/bin/sh
# cargo double for coverage-critical.sh: see scripts/test-jvm-rust-coverage.sh.
fail() { echo "cargo double: $*" >&2; exit 97; }
[ "$1" = llvm-cov ] || fail "only 'cargo llvm-cov' is supported"
shift
if [ "${1:-}" = --version ]; then
  [ -z "${LLVM_COV_MISSING:-}" ] || { echo "error: no such command: llvm-cov" >&2; exit 101; }
  echo "cargo-llvm-cov 0.8.4"
  exit 0
fi
[ "$1 $2 $3 $4" = "--locked --json --summary-only --output-path" ] || fail "unexpected arguments: $*"
dest=$5
shift 5
sel=$*
printf '%s\n' "$sel" >> cargo.log
line=$(awk -F'|' -v s="$sel" '$1 == s' cargo.scenarios)
[ -n "$line" ] || fail "no scenario for selection '$sel'"
st=$(echo "$line" | cut -d'|' -f2)
json=$(echo "$line" | cut -d'|' -f3)
[ "$json" = - ] || cp "$json" "$dest"
exit "$st"
SH
chmod +x "$work/cargo-bin/cargo"

rproject() {
  d=$work/rust-$1
  mkdir -p "$d/scripts"
  cp "$RUST" "$d/scripts/coverage-critical.sh"
  printf '%b' "$2" > "$d/scripts/coverage-critical.txt"
  : > "$d/cargo.scenarios"
}

# rjson FILE ENTRY...: an llvm-cov JSON summary in $d/FILE; each ENTRY is
# "PATH COVERED COUNT".
rjson() {
  f=$d/$1
  shift
  files=
  for e in "$@"; do
    set -- $e
    files="$files${files:+,}{\"filename\":\"/w/$1\",\"summary\":{\"lines\":{\"count\":$3,\"covered\":$2,\"percent\":$(awk -v c="$2" -v n="$3" 'BEGIN { printf "%.10f", n ? 100 * c / n : 0 }')}}}"
  done
  printf '{"data":[{"files":[%s]}],"type":"llvm.coverage.json.export"}\n' "$files" > "$f"
}

rscenario() { printf '%s|%s|%s\n' "$1" "$2" "$3" >> "$d/cargo.scenarios"; }

rgate() {
  status=0
  out=$(cd "$d" && PATH="$work/cargo-bin:$PATH" sh "${1:-scripts/coverage-critical.sh}" 2>&1) || status=$?
}

rproject at_floor 'src/booking/overlap.rs 95 --lib -- booking::overlap::\n'
rjson cov.json 'src/booking/overlap.rs 19 20' 'src/other.rs 0 50'
rscenario '--lib -- booking::overlap::' 0 cov.json
rgate
expect rust_at_floor 0 'coverage-critical: src/booking/overlap.rs 95.0% (min 95) ok'

sed 's/\$1 \* 100 >= want \* \$2/$1 * 100 > want * $2/' "$d/scripts/coverage-critical.sh" > "$d/scripts/broken.sh"
if cmp -s "$d/scripts/coverage-critical.sh" "$d/scripts/broken.sh"; then
  fail rust_broken_comparison_detected "the comparison in the gate was not found to break"
else
  rgate scripts/broken.sh
  expect rust_broken_comparison_detected 1 'is below its minimum 95'
fi

rproject below_floor 'src/booking/overlap.rs 95 --lib\n'
rjson cov.json 'src/booking/overlap.rs 94 100'
rscenario --lib 0 cov.json
rgate
expect rust_below_floor 1 'src/booking/overlap.rs 94.0% is below its minimum 95'

# A path is matched at a "/" boundary: mystore.rs is not store.rs.
rproject suffix_boundary 'src/store.rs 90 --lib\n'
rjson cov.json 'src/mystore.rs 10 10' 'src/store.rs 0 10'
rscenario --lib 0 cov.json
rgate
expect rust_suffix_boundary 1 'src/store.rs 0.0% is below its minimum 90'

# Two crates with the same relative path: ambiguous, never a pick of one.
rproject suffix_collision 'src/lib.rs 90 --lib\n'
rjson cov.json 'crates/a/src/lib.rs 10 10' 'crates/b/src/lib.rs 0 10'
rscenario --lib 0 cov.json
rgate
expect rust_suffix_collision 1 'src/lib.rs matches more than one measured file'

rproject missing_list ''
rm "$d/scripts/coverage-critical.txt"
rgate
expect rust_missing_list 1 'scripts/coverage-critical.txt not found'

rproject empty_list '\n# none\n'
rgate
expect rust_empty_list 1 'lists no modules'

rproject no_minimum 'src/a.rs\n'
rgate
expect rust_no_minimum 1 'src/a.rs has no minimum'

rproject bad_minimum 'src/a.rs high --lib\n'
rgate
expect rust_bad_minimum 1 'src/a.rs: minimum high is not a number'

rproject no_match 'src/nope.rs 95 --lib\n'
rjson cov.json 'src/a.rs 1 1'
rscenario --lib 0 cov.json
rgate
expect rust_no_match 1 'src/nope.rs matched no measured file'

rproject failed_tests 'src/a.rs 95 --lib\n'
rjson cov.json 'src/a.rs 1 1'
rscenario --lib 101 cov.json
rgate
expect rust_failed_tests 1 'src/a.rs: its tests failed'

rproject missing_report 'src/a.rs 95 --lib\n'
rscenario --lib 0 -
rgate
expect rust_missing_report 1 'src/a.rs: cargo llvm-cov wrote no report'

# The second entry's run writes nothing: the first entry's report must not be
# read again for it.
rproject stale_report 'src/a.rs 95 --lib\nsrc/a.rs 95 --test other\n'
rjson cov.json 'src/a.rs 1 1'
rscenario --lib 0 cov.json
rscenario '--test other' 0 -
rgate
expect rust_stale_report 1 'src/a.rs 100.0% (min 95) ok' 'src/a.rs: cargo llvm-cov wrote no report'

rproject first_failure_survives 'src/low.rs 95 --test low\nsrc/high.rs 95 --test high\n'
rjson low.json 'src/low.rs 1 2' 'src/high.rs 10 10'
rjson high.json 'src/low.rs 2 2' 'src/high.rs 10 10'
rscenario '--test low' 0 low.json
rscenario '--test high' 0 high.json
rgate
expect rust_first_failure_survives 1 'src/low.rs 50.0% is below its minimum 95' 'src/high.rs 100.0% (min 95) ok'

# A last line without a newline is still an entry: alone, and after an entry
# that passed (its failure must not be lost).
rproject final_line_no_newline 'src/low.rs 95 --test low'
rjson low.json 'src/low.rs 1 2'
rscenario '--test low' 0 low.json
rgate
expect rust_final_line_no_newline 1 'src/low.rs 50.0% is below its minimum 95'

rproject final_line_after_pass 'src/high.rs 95 --test high\nsrc/low.rs 95 --test low'
rjson high.json 'src/high.rs 10 10'
rjson low.json 'src/low.rs 1 2'
rscenario '--test high' 0 high.json
rscenario '--test low' 0 low.json
rgate
expect rust_final_line_after_pass 1 'src/high.rs 100.0% (min 95) ok' 'src/low.rs 50.0% is below its minimum 95'

rproject final_line_passes 'src/high.rs 95 --test high'
rjson high.json 'src/high.rs 10 10'
rscenario '--test high' 0 high.json
rgate
expect rust_final_line_passes 0 'src/high.rs 100.0% (min 95) ok'

# An empty selection, or a bare `--`, would run the whole suite: refused
# before cargo runs.
for c in 'empty_selection|src/a.rs 95' 'empty_selection_spaces|src/a.rs 95   ' 'bare_separator|src/a.rs 95 --' 'bare_separator_spaces|src/a.rs 95 --  '; do
  name=${c%%|*}
  entry=${c#*|}
  rproject "$name" "$entry\n"
  rgate
  expect "rust_$name" 1 'src/a.rs has no test selection'
  if [ -s "$d/cargo.log" ]; then
    fail "rust_${name}_no_run" "cargo ran: $(cat "$d/cargo.log")"
  else
    pass "rust_${name}_no_run"
  fi
done

# Line counts must be whole nonnegative numbers with covered <= count; each
# case would otherwise pass or crash the comparison.
for c in 'missing_covered|{"count":10}' \
  'missing_count|{"covered":10}' \
  'missing_lines|null' \
  'null_covered|{"covered":null,"count":10}' \
  'string_covered|{"covered":"10","count":10}' \
  'string_count|{"covered":10,"count":"10"}' \
  'negative_covered|{"covered":-1,"count":10}' \
  'negative_both|{"covered":-5,"count":-1}' \
  'fractional_covered|{"covered":9.5,"count":10}' \
  'covered_above_count|{"covered":11,"count":10}' \
  'lines_not_object|[10,10]'; do
  name=${c%%|*}
  lines=${c#*|}
  rproject "$name" 'src/a.rs 95 --lib\n'
  printf '{"data":[{"files":[{"filename":"/w/src/a.rs","summary":{"lines":%s}}]}]}\n' "$lines" > "$d/cov.json"
  rscenario --lib 0 cov.json
  rgate
  expect "rust_$name" 1 "src/a.rs: the report's line counts are missing or invalid"
done

rproject tool_missing 'src/a.rs 95 --lib\n'
status=0
out=$(cd "$d" && PATH="$work/cargo-bin:$PATH" LLVM_COV_MISSING=1 sh scripts/coverage-critical.sh 2>&1) || status=$?
expect rust_tool_missing 1 'cargo-llvm-cov not installed'

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
