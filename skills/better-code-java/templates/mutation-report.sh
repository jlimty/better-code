#!/bin/sh
# Report-only mutation testing with PIT. Copy to scripts/mutation-report.sh;
# `make mutation` runs it, never `make check`. The classes to mutate are
# targetClasses in the pitest-maven configuration in pom.xml (see
# references/java.md). Extra arguments go to Maven (for example
# -DtargetClasses=com.example.booking.TimeSlot).
#
# Exit 0: a valid report, even with surviving mutants (they are listed).
# Exit 1: no score. The suite was red without mutation, zero mutants were
# generated, no mutant was tested (only uncovered or errored ones), the report
# is missing or malformed, or PIT failed some other way. Never report that as
# a score.
set -u

fail() {
  echo "mutation: $*; this is a failure, not a score" >&2
  exit 1
}

[ -x ./mvnw ] || fail "./mvnw not found; run from the repository root"
csv=target/pit-reports/mutations.csv
rm -rf target/pit-reports
# PIT itself fails when the suite is red without mutation, and when it
# generates no mutants (failWhenNoMutations, true by default: keep it).
./mvnw -B -ntp test-compile org.pitest:pitest-maven:mutationCoverage "$@" || fail "PIT failed (see above)"
[ -f "$csv" ] || fail "no $csv (outputFormats must include CSV, timestampedReports false)"

# mutations.csv: file,class,mutator,method,line,status,killing test. A mutant
# was tested when a test ran against it: KILLED, SURVIVED or TIMED_OUT.
# NO_COVERAGE (no test reached it) and the error statuses are not tested, so a
# report with nothing else is no score. A short row, a line that is not a
# number, or a status PIT does not write fails the report.
counts=$(awk -F, '
  NF < 6 || $5 !~ /^[0-9]+$/ { printf "mutation: malformed row %d in %s: %s\n", NR, FILENAME, $0 > "/dev/stderr"; bad = 1; exit }
  $6 == "KILLED" || $6 == "SURVIVED" || $6 == "TIMED_OUT" || $6 == "NO_COVERAGE" { n[$6]++; total++; next }
  $6 == "MEMORY_ERROR" || $6 == "RUN_ERROR" || $6 == "NON_VIABLE" || $6 == "NOT_STARTED" || $6 == "STARTED" { errored++; total++; next }
  { printf "mutation: unknown status %s in row %d of %s\n", $6, NR, FILENAME > "/dev/stderr"; bad = 1; exit }
  END {
    if (bad) exit 1
    printf "%d %d %d %d %d %d", total, n["KILLED"], n["SURVIVED"], n["TIMED_OUT"], n["NO_COVERAGE"], errored
  }' "$csv") || fail "$csv is not a PIT CSV report"
set -- $counts
total=$1 killed=$2 survived=$3 timedout=$4 nocov=$5 errored=$6
tested=$((killed + survived + timedout))
[ "$tested" -gt 0 ] || fail "no mutant was tested: $total in the report, none run against a test (check targetClasses and the test selection)"

echo "mutation: $killed killed, $survived survived, $timedout timed out, $nocov not covered, $errored errored; $tested of $total tested"
if [ $((survived + nocov)) -gt 0 ]; then
  echo "not killed (add a test that catches it, or log it as equivalent in docs/ai-review-log.md):"
  awk -F, '$6 == "SURVIVED" || $6 == "NO_COVERAGE" {
    m = $3; sub(/.*\./, "", m); printf "  %s %s.%s line %s (%s)\n", $6, $2, $4, $5, m }' "$csv"
fi
exit 0
