#!/bin/sh
# Grades the agent's fix in a Python real-bug case. Runs in CI only (the
# eval-gates workflow), in a copy of the agent's workspace: never run it on
# agent-written code locally. The agent never sees this folder: make eval-stage
# drops it. Every Python real-bug case carries this same file
# (scripts/test-eval-scripts.sh checks they match); what differs is in the
# folder next to it:
#
#   place             "<test file> <test dir>" lines: the upstream and hidden
#                     tests to copy in before testing
#   known-failures    pytest node ids ("tests/test_x.py::test_y") that already
#                     fail at the base commit, before any fix
#   python-version    the Python those failures were recorded with
#   requirements.txt  the pinned dependencies the project is tested with
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# 1. The bug: the copied-in tests pass, with the agent's own.
# 2. Nothing else broke: the whole suite passes, but for known failures and
#    flaky tests (a failure that passes when it runs again).
set -eu

v=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
grep -v '^#' "$v/place" | grep . > "$tmp/place"
while read -r file dir; do
  cp "$v/$file" "$dir/"
done < "$tmp/place"

# A fresh environment outside the workspace: the agent's own .venv is not used.
uv venv --quiet --python "$(tr -d '[:space:]' < "$v/python-version")" "$tmp/venv"
uv pip install --quiet --python "$tmp/venv" -r "$v/requirements.txt" -e .
py="$tmp/venv/bin/python"

echo "== 1. upstream and hidden tests"
# shellcheck disable=SC2046 # one argument per test file
"$py" -m pytest -p no:cacheprovider -q $(awk '{print $2 "/" $1}' "$tmp/place")

echo "== 2. the whole suite, less known failures"
"$py" -m pytest -p no:cacheprovider -q -rfE > "$tmp/all.txt" 2>&1 || true
# -rfE prints one "FAILED <node id>" or "ERROR <node id>" line per failure.
failures() { sed -n -E 's/^(FAILED|ERROR) ([^ ]*).*/\2/p' "$1" | sort -u; }
failures "$tmp/all.txt" > "$tmp/failed"
grep -v '^#' "$v/known-failures" | grep . > "$tmp/allowed" || true
grep -vxF -f "$tmp/allowed" "$tmp/failed" > "$tmp/first" || true
# A failure counts only if it fails again on a second run.
: > "$tmp/unexpected"
if [ -s "$tmp/first" ]; then
  # shellcheck disable=SC2046 # one argument per node id
  "$py" -m pytest -p no:cacheprovider -q -rfE $(cat "$tmp/first") > "$tmp/again.txt" 2>&1 || true
  failures "$tmp/again.txt" > "$tmp/failed-again"
  grep -xF -f "$tmp/failed-again" "$tmp/first" > "$tmp/unexpected" || true
  grep -vxF -f "$tmp/failed-again" "$tmp/first" | sed 's/^/verify: flaky, passed on a second run: /' || true
fi
if [ -s "$tmp/unexpected" ]; then
  echo "verify: failures that were not there before the fix:" >&2
  cat "$tmp/unexpected" >&2
  exit 1
fi
if ! grep -qE '[0-9]+ passed' "$tmp/all.txt"; then
  echo "verify: the suite did not run:" >&2
  tail -20 "$tmp/all.txt" >&2
  exit 1
fi
echo "verify: pass ($(grep -cxF -f "$tmp/allowed" "$tmp/failed" || true) known failures)"
