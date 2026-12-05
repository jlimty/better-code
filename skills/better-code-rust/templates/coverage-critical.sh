#!/bin/sh
# Critical-module coverage: each module listed in scripts/coverage-critical.txt
# is measured from its own tests only, so tests for other modules cannot meet
# its bar for it. Copy to scripts/coverage-critical.sh; `make test` runs it
# after the total floor.
#
# Each line of the list: PATH MIN CARGO-TEST-SELECTION...
#   src/booking/overlap.rs  100  --lib -- booking::overlap::
#   src/booking/store.rs     95  --test booking_rules --test concurrency
# The selection is passed to `cargo llvm-cov` as it would be to `cargo test`:
# targets (--lib, --test NAME), then `--` and an optional test-name filter
# (`cargo llvm-cov` takes the filter only after `--`).
#
# It fails when the list is missing or empty, when a tool is missing, when the
# selected tests fail, when PATH matches no measured file, or when line
# coverage is below MIN. A missing tool is not a pass.
set -eu

list=${1:-scripts/coverage-critical.txt}
[ -f "$list" ] || { echo "coverage-critical: $list not found" >&2; exit 1; }
command -v jq > /dev/null 2>&1 || { echo "coverage-critical: jq not found; this gate needs it" >&2; exit 1; }
cargo llvm-cov --version > /dev/null 2>&1 || {
  echo "coverage-critical: cargo-llvm-cov not installed (run make tools)" >&2
  exit 1
}

# An explicit template: without one, macOS mktemp ignores TMPDIR, and the
# gate fails where only TMPDIR is writable (sandboxes, some CI runners).
out=$(mktemp -d "${TMPDIR:-/tmp}/coverage-critical.XXXXXX")
trap 'rm -rf "$out"' EXIT
checked=0
failed=0
while read -r path min selection; do
  case $path in '' | \#*) continue ;; esac
  checked=$((checked + 1))
  [ -n "$min" ] || { echo "coverage-critical: $path has no minimum" >&2; failed=1; continue; }
  # The selection is a list of cargo arguments, split on purpose.
  # shellcheck disable=SC2086
  if ! cargo llvm-cov --locked --json --summary-only --output-path "$out/cov.json" $selection < /dev/null; then
    echo "coverage-critical: $path: its tests failed" >&2
    failed=1
    continue
  fi
  pct=$(jq -r --arg p "/$path" '
    [.data[0].files[] | select(.filename | endswith($p)) | .summary.lines.percent]
    | if length == 1 then .[0] else "none" end' "$out/cov.json")
  if [ "$pct" = none ]; then
    echo "coverage-critical: $path matched no measured file (check the path and the selection)" >&2
    failed=1
  elif awk -v got="$pct" -v want="$min" 'BEGIN { exit !(got + 0 >= want + 0) }'; then
    printf 'coverage-critical: %s %.1f%% (min %s) ok\n' "$path" "$pct" "$min"
  else
    printf 'coverage-critical: %s %.1f%% is below its minimum %s\n' "$path" "$pct" "$min" >&2
    failed=1
  fi
done < "$list"

[ "$checked" -gt 0 ] || { echo "coverage-critical: $list lists no modules" >&2; exit 1; }
exit "$failed"
