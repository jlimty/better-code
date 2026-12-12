#!/bin/sh
# Report-only mutation testing with cargo-mutants. Copy to
# scripts/mutation-report.sh; `make mutation` runs it, never `make check`.
# The modules to mutate are listed in .cargo/mutants.toml (examine_globs).
# Extra arguments go to `cargo mutants` (for example --in-diff).
#
# Exit 0: a valid report, even with missed mutants (they are listed).
# Exit 1: no score. The baseline tests failed, zero mutants were tested, a tool
# is missing, the report is missing or malformed, or cargo-mutants failed some
# other way. Never report that as a score.
set -u

fail() {
  echo "mutation: $*; this is a failure, not a score" >&2
  exit 1
}

command -v jq > /dev/null 2>&1 || fail "jq not found"
cargo mutants --version > /dev/null 2>&1 || fail "cargo-mutants not installed (run make tools)"

rm -rf mutants.out mutants.out.old
status=0
# One job (the default): parallel jobs against a shared database file or server
# break each other's tests, and those mutants would count as caught.
cargo mutants --no-shuffle "$@" || status=$?

out=mutants.out/outcomes.json
if [ ! -f "$out" ]; then
  [ "$status" -ne 0 ] || fail "no mutant was tested (cargo-mutants found none: check examine_globs in .cargo/mutants.toml)"
  fail "cargo mutants exited $status and wrote no $out"
fi
jq -e . "$out" > /dev/null 2>&1 || fail "$out is not valid JSON"
baseline=$(jq -r '[.outcomes[]? | select(.scenario == "Baseline") | .summary] | first // "none"' "$out")
[ "$baseline" = Success ] || fail "the baseline tests did not pass (baseline: $baseline)"
case $status in
  0 | 2 | 3) ;; # 0 all caught, 2 some missed, 3 some timed out
  *) fail "cargo mutants exited $status" ;;
esac

counts=$(jq -r '[.caught, .missed, .timeout, .unviable]
  | if all(type == "number" and . >= 0 and . == floor) then map(tostring) | join(" ") else empty end' "$out")
[ -n "$counts" ] || fail "$out lacks numeric caught, missed, timeout and unviable counts"
set -- $counts
caught=$1 missed=$2 timeout=$3 unviable=$4
tested=$((caught + missed + timeout))
[ "$tested" -gt 0 ] || fail "no mutant was tested (check examine_globs in .cargo/mutants.toml)"

echo "mutation: $caught caught, $missed missed, $timeout timed out of $tested tested ($unviable unviable, not counted)"
if [ "$missed" -gt 0 ]; then
  echo "missed (add a test that catches it, or log it as equivalent in docs/ai-review-log.md):"
  sed 's/^/  /' mutants.out/missed.txt
fi
if [ "$timeout" -gt 0 ]; then
  echo "timed out (often an infinite loop; caught by the timeout, but check it):"
  sed 's/^/  /' mutants.out/timeout.txt
fi
exit 0
