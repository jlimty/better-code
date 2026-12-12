#!/bin/sh
# Critical-class coverage: each class listed in scripts/coverage-critical.txt is
# measured from its own tests only, so tests for other classes cannot meet its
# bar for it. Copy to scripts/coverage-critical.sh; `make coverage-critical`
# runs it after `./mvnw verify`.
#
# Each line of the list: CLASS MIN MAVEN-TEST-SELECTION...
#   com.example.booking.TimeSlot           100  -Dtest=TimeSlotTest
#   com.example.booking.BookingRepository   95  -Dit.test=BookingApiIT,BookingConcurrencyIT
# The selection is -Dtest=... (surefire) and/or -Dit.test=... (failsafe). A
# side the selection does not name is skipped, not run in full. Nested classes
# (TimeSlot.Builder) count toward CLASS.
#
# It needs the JaCoCo layout in references/java.md: one report from all the
# .exec files of the run, at target/site/jacoco/jacoco.csv. It deletes the
# .exec files before each run (JaCoCo appends to them), and passes
# -Djacoco.haltOnFailure=false so the total floor, which a partial run cannot
# meet, does not stop it.
#
# It fails when the list is missing or empty, when an entry names neither a
# nonempty -Dtest= nor a nonempty -Dit.test= (an empty -Dtest= runs every
# test, so other classes' tests would count), when the selected tests fail,
# when CLASS matches nothing in the report, when a matching row's line counts
# are missing or not whole nonnegative numbers, or when line coverage is below
# MIN, compared from the line counts without rounding.
set -eu

list=${1:-scripts/coverage-critical.txt}
[ -f "$list" ] || { echo "coverage-critical: $list not found" >&2; exit 1; }
[ -x ./mvnw ] || { echo "coverage-critical: ./mvnw not found; run from the repository root" >&2; exit 1; }
csv=target/site/jacoco/jacoco.csv

checked=0
failed=0
# `|| [ -n "$class" ]` also reads a last line that has no newline.
while read -r class min selection || [ -n "$class" ]; do
  case $class in '' | \#*) continue ;; esac
  checked=$((checked + 1))
  [ -n "$min" ] || { echo "coverage-critical: $class has no minimum" >&2; failed=1; continue; }
  case $min in *[!0-9.]* | .* | *.*.*) echo "coverage-critical: $class: minimum $min is not a number" >&2; failed=1; continue ;; esac
  # The selection is a list of Maven arguments, split on purpose but never
  # globbed (-Dtest=*Test is a surefire pattern, not a file name).
  unit=-Dtest=NONE
  its=-DskipITs
  empty=
  set -f
  # shellcheck disable=SC2086
  for arg in $selection; do
    case $arg in
      -Dtest= | -Dit.test=) empty=$arg ;;
      -Dtest=*) unit= ;;
      -Dit.test=*) its= ;;
    esac
  done
  set +f
  if [ -n "$empty" ]; then
    echo "coverage-critical: $class: $empty has no value (it would run every test)" >&2
    failed=1
    continue
  fi
  if [ -n "$unit" ] && [ -n "$its" ]; then
    echo "coverage-critical: $class has no test selection (give -Dtest=... or -Dit.test=...)" >&2
    failed=1
    continue
  fi
  rm -f target/*.exec "$csv"
  set -f
  # shellcheck disable=SC2086
  if ! ./mvnw -B -ntp -q verify -Djacoco.haltOnFailure=false -Dspotless.check.skip=true \
    -Dsurefire.failIfNoSpecifiedTests=false -Dfailsafe.failIfNoSpecifiedTests=false \
    $unit $its $selection < /dev/null; then
    set +f
    echo "coverage-critical: $class: its tests failed" >&2
    failed=1
    continue
  fi
  set +f
  [ -f "$csv" ] || { echo "coverage-critical: $class: no $csv (check the JaCoCo report setup)" >&2; failed=1; continue; }
  # jacoco.csv: GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,
  # BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,...
  # The verdict compares the line counts themselves; the one-decimal figure is
  # only for the message (94.96% would print as 95.0).
  result=$(awk -F, -v cls="$class" -v want="$min" '
    NR > 1 {
      name = $2 "." $3
      if (name == cls || index(name, cls ".") == 1) {
        found = 1
        if ($8 !~ /^[0-9]+$/ || $9 !~ /^[0-9]+$/) { bad = name; exit }
        missed += $8; covered += $9
      }
    }
    END {
      total = missed + covered
      if (bad != "") print "invalid " bad
      else if (!found) print "none"
      else if (total == 0) print "empty"
      else printf "%s %.1f\n", (covered * 100 >= want * total ? "ok" : "low"), 100 * covered / total
    }' "$csv")
  case $result in
    none) echo "coverage-critical: $class matched no class in the report (check the name)" >&2; failed=1 ;;
    "invalid "*) echo "coverage-critical: $class: the report's line counts for ${result#invalid } are missing or invalid" >&2; failed=1 ;;
    empty) echo "coverage-critical: $class has no lines to measure" >&2; failed=1 ;;
    "ok "*) echo "coverage-critical: $class ${result#ok }% (min $min) ok" ;;
    *)
      echo "coverage-critical: $class ${result#low }% is below its minimum $min" >&2
      failed=1
      ;;
  esac
done < "$list"

[ "$checked" -gt 0 ] || { echo "coverage-critical: $list lists no classes" >&2; exit 1; }
exit "$failed"
