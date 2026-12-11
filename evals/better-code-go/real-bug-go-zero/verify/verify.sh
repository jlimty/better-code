#!/bin/sh
# Grades the agent's fix for go-zero issue #1969. Runs in CI only (the
# eval-gates workflow), in a copy of the agent's workspace: never run it on
# agent-written code locally. The agent never sees this folder: make eval-stage
# drops it from the staged cases.
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# 1. The bug: upstream's test (renamed) and the hidden checks pass, with the
#    rest of core/mapping's tests, the agent's own included.
# 2. Nothing else broke: every package's tests pass, but for the ones in
#    known-failures, which already fail at the base commit on this Go version.
set -eu

v=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$v/eval_upstream_1969_test.go" "$v/eval_hidden_1969_test.go" core/mapping/

echo "== 1. upstream test, hidden checks and core/mapping"
go test -count=1 ./core/mapping/

echo "== 2. every package, less known failures"
go test -count=1 -json ./... > "$tmp/all.json" || true
# A failed test is "package test"; a failed package (build error, panic or
# failed tests) is "package -". A package with a known failing test may fail.
jq -r 'select(.Action == "fail") | "\(.Package) \(.Test // "-")"' "$tmp/all.json" | sort -u > "$tmp/failed"
grep -v '^#' "$v/known-failures" | grep . > "$tmp/allowed"
awk '{print $1 " -"}' "$tmp/allowed" >> "$tmp/allowed"
grep -vxF -f "$tmp/allowed" "$tmp/failed" > "$tmp/unexpected" || true
if [ -s "$tmp/unexpected" ]; then
  echo "verify: failures that were not there before the fix:" >&2
  cat "$tmp/unexpected" >&2
  exit 1
fi
echo "verify: pass ($(grep -vc ' -$' "$tmp/failed" || true) known test failures)"
