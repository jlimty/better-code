#!/bin/sh
# Grades the agent's fix in a TypeScript real-bug case. Runs in CI only (the
# eval-gates workflow), in a copy of the agent's workspace: never run it on
# agent-written code locally. The agent never sees this folder: make eval-stage
# drops it. Every TypeScript real-bug case carries this same file
# (scripts/test-eval-scripts.sh checks they match); what differs is in the
# folder next to it:
#
#   place           "<test file> <test dir>" lines: the upstream and hidden
#                   tests to copy in before testing
#   known-failures  "<test file> <full test name>" lines that already fail at
#                   the base commit, before any fix ("<test file> -" for a
#                   file that fails to run at all)
#   node-version    the Node those failures were recorded with (eval-gates.yml)
#   test-command    the project's Jest command, without file arguments
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# 1. The bug: the copied-in tests pass, with the agent's own.
# 2. Nothing else broke: the whole suite passes, but for known failures and
#    flaky tests (a failure that passes when its file runs again).
set -eu

v=$(cd "$1" && pwd)
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
grep -v '^#' "$v/place" | grep . > "$tmp/place"
while read -r file dir; do
  cp "$v/$file" "$dir/"
done < "$tmp/place"
cmd=$(grep -v '^#' "$v/test-command" | grep . | head -1)

# From the lock, with no dependency's install scripts.
npm ci --ignore-scripts --no-audit --no-fund --loglevel=error

echo "== 1. upstream and hidden tests"
# shellcheck disable=SC2046,SC2086 # the command and one argument per test file
$cmd $(awk '{print $2 "/" $1}' "$tmp/place")

echo "== 2. the whole suite, less known failures"
# A failed test is "file full name"; a file that failed with no failed test
# (a compile error, say) is "file -".
failures() {
  jq -r --arg root "$root/" '.testResults[] | (.name | ltrimstr($root)) as $f
    | ([.assertionResults[] | select(.status == "failed") | "\($f) \(.fullName)"]) as $t
    | if ($t | length) > 0 then $t[] elif .status == "failed" then "\($f) -" else empty end' "$1" | sort -u
}
# shellcheck disable=SC2086 # the command
$cmd --json --outputFile="$tmp/all.json" > "$tmp/all.log" 2>&1 || true
[ -s "$tmp/all.json" ] || { echo "verify: the suite did not run:" >&2; tail -20 "$tmp/all.log" >&2; exit 1; }
failures "$tmp/all.json" > "$tmp/failed"
grep -v '^#' "$v/known-failures" | grep . > "$tmp/allowed" || true
grep -vxF -f "$tmp/allowed" "$tmp/failed" > "$tmp/first" || true
# A failure counts only if its file fails it again on a second run.
: > "$tmp/unexpected"
if [ -s "$tmp/first" ]; then
  # shellcheck disable=SC2046,SC2086 # the command and one argument per file
  $cmd --json --outputFile="$tmp/again.json" $(awk '{print $1}' "$tmp/first" | sort -u) > /dev/null 2>&1 || true
  if [ -s "$tmp/again.json" ]; then failures "$tmp/again.json" > "$tmp/failed-again"; else cp "$tmp/first" "$tmp/failed-again"; fi
  grep -xF -f "$tmp/failed-again" "$tmp/first" > "$tmp/unexpected" || true
  grep -vxF -f "$tmp/failed-again" "$tmp/first" | sed 's/^/verify: flaky, passed on a second run: /' || true
fi
if [ -s "$tmp/unexpected" ]; then
  echo "verify: failures that were not there before the fix:" >&2
  cat "$tmp/unexpected" >&2
  exit 1
fi
echo "verify: pass ($(grep -cxF -f "$tmp/allowed" "$tmp/failed" || true) known failures)"
