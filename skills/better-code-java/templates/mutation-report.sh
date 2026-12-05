#!/bin/sh
# Report-only mutation testing with PIT. Copy to scripts/mutation-report.sh;
# `make mutation` runs it, never `make check`. The classes to mutate are
# targetClasses in the pitest-maven configuration in pom.xml (see
# references/java.md). Extra arguments go to Maven (for example
# -DtargetClasses=com.example.booking.TimeSlot).
#
# Exit 0: a valid report, even with surviving mutants (they are listed).
# Exit 1: no score. The suite was red without mutation, zero mutants were
# generated, the report is missing, or PIT failed some other way. Never report
# that as a score.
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

# mutations.csv: file,class,mutator,method,line,status,killing test
counts=$(awk -F, '
  { n[$6]++; total++ }
  END {
    printf "%d %d %d %d %d", total, n["KILLED"], n["SURVIVED"], n["NO_COVERAGE"], n["TIMED_OUT"] + n["MEMORY_ERROR"] + n["RUN_ERROR"]
  }' "$csv")
set -- $counts
total=$1 killed=$2 survived=$3 nocov=$4 other=$5
[ "$total" -gt 0 ] || fail "no mutant was tested (check targetClasses)"

echo "mutation: $killed killed, $survived survived, $nocov not covered, $other timed out or errored, of $total"
if [ $((survived + nocov)) -gt 0 ]; then
  echo "not killed (add a test that catches it, or log it as equivalent in docs/ai-review-log.md):"
  awk -F, '$6 == "SURVIVED" || $6 == "NO_COVERAGE" {
    m = $3; sub(/.*\./, "", m); printf "  %s %s.%s line %s (%s)\n", $6, $2, $4, $5, m }' "$csv"
fi
exit 0
