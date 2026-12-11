#!/bin/sh
# Grades the agent's fix in a real-bug case. Runs in CI only (the eval-gates
# workflow), in a copy of the agent's workspace: never run it on agent-written
# code locally. The agent never sees this folder: make eval-stage drops it.
# Every real-bug case carries this same file (scripts/test-eval-scripts.sh
# checks they match); what differs is in the folder next to it:
#
#   place           "<test file> <package dir>" lines: the upstream and hidden
#                   tests to copy in before testing
#   known-failures  "<package> <test>" lines that already fail at the base
#                   commit on this Go version, before any fix
#   go-version      the Go those failures were recorded with (eval-gates.yml)
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# 1. The bug: every package named in place passes, with the copied-in tests
#    and the agent's own.
# 2. Nothing else broke: every package's tests pass, but for known failures
#    and flaky tests (a failure that passes when its package runs again).
set -eu

v=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
grep -v '^#' "$v/place" | grep . > "$tmp/place"
while read -r file dir; do
  cp "$v/$file" "$dir/"
done < "$tmp/place"

echo "== 1. upstream and hidden tests, in their packages"
# shellcheck disable=SC2046 # one argument per package dir
go test -count=1 $(awk '{print "./" $2 "/"}' "$tmp/place" | sort -u)

echo "== 2. every package, less known failures"
go test -count=1 -json ./... > "$tmp/all.json" || true
# A failed test is "package test"; a failed package (build error, panic or
# failed tests) is "package -". A package with a known failing test may fail.
jq -r 'select(.Action == "fail") | "\(.Package) \(.Test // "-")"' "$tmp/all.json" | sort -u > "$tmp/failed"
grep -v '^#' "$v/known-failures" | grep . > "$tmp/allowed" || true
awk '{print $1 " -"}' "$tmp/allowed" > "$tmp/pkgs"
cat "$tmp/pkgs" >> "$tmp/allowed"
grep -vxF -f "$tmp/allowed" "$tmp/failed" > "$tmp/first" || true
# A flaky test fails one run and passes the next (go-zero's core/logx
# TestTraceLog does on CI). Unexpected failures count only if their packages
# fail them again on a second run.
: > "$tmp/unexpected"
if [ -s "$tmp/first" ]; then
  # shellcheck disable=SC2046 # one argument per package
  go test -count=1 -json $(awk '{print $1}' "$tmp/first" | sort -u) > "$tmp/again.json" || true
  jq -r 'select(.Action == "fail") | "\(.Package) \(.Test // "-")"' "$tmp/again.json" | sort -u > "$tmp/failed-again"
  grep -xF -f "$tmp/failed-again" "$tmp/first" > "$tmp/unexpected" || true
  grep -vxF -f "$tmp/failed-again" "$tmp/first" | sed 's/^/verify: flaky, passed on a second run: /' || true
fi
if [ -s "$tmp/unexpected" ]; then
  echo "verify: failures that were not there before the fix:" >&2
  cat "$tmp/unexpected" >&2
  exit 1
fi
echo "verify: pass ($(grep -xF -f "$tmp/allowed" "$tmp/failed" | grep -vc ' -$' || true) known test failures)"
