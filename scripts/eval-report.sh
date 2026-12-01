#!/bin/sh
# Prints the eval gate check's result per project from a finished run.
#
#   sh scripts/eval-report.sh JOBS_JSON
#
# JOBS_JSON is `gh run view <id> --json jobs` for an eval-gates.yml run. Each
# job named "gates (<id>)" is one project: "pass" if the job succeeded, and
# "filled-in" if its "CI filled in dependencies" step ran, meaning make check
# passed or failed only after CI resolved dependencies the agent could not.
# Exits 1 if any job in the run (including `list`) did not succeed, or if
# there are no gates jobs.
set -eu

die() {
  echo "eval-report: $*" >&2
  exit 1
}

[ $# -eq 1 ] || die "usage: eval-report.sh JOBS_JSON"
[ -f "$1" ] || die "no such file: $1"

gates=$(jq '[.jobs[] | select(.name | startswith("gates ("))] | length' "$1")
if [ "$gates" -eq 0 ]; then
  jq -r '.jobs[] | "eval-report: job \(.name): \(.conclusion)"' "$1" >&2
  die "the run has no gates jobs, so no project was checked"
fi

jq -r '.jobs[] | select(.name | startswith("gates (")) |
  [ (.name | ltrimstr("gates (") | rtrimstr(")")),
    (if .conclusion == "success" then "pass" else "FAIL" end),
    (if any(.steps[]?; .name == "CI filled in dependencies" and .conclusion == "success")
     then "filled-in" else "-" end) ] | @tsv' "$1" |
  awk -F '\t' '{ printf "%-24s %-5s %s\n", $1, $2, $3 }'

jq -r '.jobs[] | select((.name | startswith("gates (")) | not) | select(.conclusion != "success") |
  "job \(.name): \(.conclusion)"' "$1"

passed=$(jq '[.jobs[] | select(.name | startswith("gates (")) | select(.conclusion == "success")] | length' "$1")
echo "$passed passed, $((gates - passed)) failed"
bad=$(jq '[.jobs[] | select(.conclusion != "success")] | length' "$1")
[ "$bad" -eq 0 ]
