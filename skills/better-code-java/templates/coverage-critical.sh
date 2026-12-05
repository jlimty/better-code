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
# It fails when the list is missing or empty, when the selected tests fail,
# when CLASS matches nothing in the report, or when line coverage is below MIN.
set -eu

list=${1:-scripts/coverage-critical.txt}
[ -f "$list" ] || { echo "coverage-critical: $list not found" >&2; exit 1; }
[ -x ./mvnw ] || { echo "coverage-critical: ./mvnw not found; run from the repository root" >&2; exit 1; }
csv=target/site/jacoco/jacoco.csv

checked=0
failed=0
while read -r class min selection; do
  case $class in '' | \#*) continue ;; esac
  checked=$((checked + 1))
  [ -n "$min" ] || { echo "coverage-critical: $class has no minimum" >&2; failed=1; continue; }
  case $selection in *-Dtest=*) unit= ;; *) unit=-Dtest=NONE ;; esac
  case $selection in *-Dit.test=*) its= ;; *) its=-DskipITs ;; esac
  rm -f target/*.exec "$csv"
  # The selection is a list of Maven arguments, split on purpose.
  # shellcheck disable=SC2086
  if ! ./mvnw -B -ntp -q verify -Djacoco.haltOnFailure=false -Dspotless.check.skip=true \
    -Dsurefire.failIfNoSpecifiedTests=false -Dfailsafe.failIfNoSpecifiedTests=false \
    $unit $its $selection < /dev/null; then
    echo "coverage-critical: $class: its tests failed" >&2
    failed=1
    continue
  fi
  [ -f "$csv" ] || { echo "coverage-critical: $class: no $csv (check the JaCoCo report setup)" >&2; failed=1; continue; }
  # jacoco.csv: GROUP,PACKAGE,CLASS,INSTRUCTION_MISSED,INSTRUCTION_COVERED,
  # BRANCH_MISSED,BRANCH_COVERED,LINE_MISSED,LINE_COVERED,...
  result=$(awk -F, -v want="$class" '
    NR > 1 {
      name = $2 "." $3
      if (name == want || index(name, want ".") == 1) { found = 1; missed += $8; covered += $9 }
    }
    END {
      if (!found) print "none"
      else if (missed + covered == 0) print "empty"
      else printf "%.1f", 100 * covered / (missed + covered)
    }' "$csv")
  case $result in
    none) echo "coverage-critical: $class matched no class in the report (check the name)" >&2; failed=1 ;;
    empty) echo "coverage-critical: $class has no lines to measure" >&2; failed=1 ;;
    *)
      if awk -v got="$result" -v want="$min" 'BEGIN { exit !(got + 0 >= want + 0) }'; then
        echo "coverage-critical: $class $result% (min $min) ok"
      else
        echo "coverage-critical: $class $result% is below its minimum $min" >&2
        failed=1
      fi
      ;;
  esac
done < "$list"

[ "$checked" -gt 0 ] || { echo "coverage-critical: $list lists no classes" >&2; exit 1; }
exit "$failed"
