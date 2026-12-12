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
# It fails when the list is missing or empty, when an entry has no selection
# (an empty one, or a bare `--`, would run the whole suite and let other
# modules' tests count), when a tool is missing, when the selected tests fail
# or write no report, when PATH matches no measured file or more than one (two
# crates with the same src/lib.rs: give a longer path), when the report's line
# counts for PATH are missing, not whole nonnegative numbers, or have covered
# above total, or when line coverage is below MIN, compared from the line
# counts without rounding. A missing tool is not a pass.
set -eu
# The selection is split into cargo arguments on purpose, but never globbed.
set -f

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
# `|| [ -n "$path" ]` also reads a last line that has no newline.
while read -r path min selection || [ -n "$path" ]; do
  case $path in '' | \#*) continue ;; esac
  checked=$((checked + 1))
  [ -n "$min" ] || { echo "coverage-critical: $path has no minimum" >&2; failed=1; continue; }
  case $min in *[!0-9.]* | .* | *.*.*) echo "coverage-critical: $path: minimum $min is not a number" >&2; failed=1; continue ;; esac
  case $selection in
    '' | --) echo "coverage-critical: $path has no test selection (it would run the whole suite)" >&2; failed=1; continue ;;
  esac
  # A report from the previous entry must not be read for this one.
  rm -f "$out/cov.json"
  # The selection is a list of cargo arguments, split on purpose.
  # shellcheck disable=SC2086
  if ! cargo llvm-cov --locked --json --summary-only --output-path "$out/cov.json" $selection < /dev/null; then
    echo "coverage-critical: $path: its tests failed" >&2
    failed=1
    continue
  fi
  [ -f "$out/cov.json" ] || { echo "coverage-critical: $path: cargo llvm-cov wrote no report" >&2; failed=1; continue; }
  # PATH matches a measured file whose name ends in "/PATH". The verdict
  # compares the line counts; the one-decimal figure is only for the message.
  counts=$(jq -r --arg p "/$path" '
    [.data[0].files[]? | select(.filename | endswith($p)) | .summary.lines]
    | if length == 0 then "none" elif length > 1 then "many"
      else
        def count: type == "number" and . >= 0 and . == floor;
        .[0] as $l
        | if ($l | type) == "object" and ($l.covered | count) and ($l.count | count)
            and $l.covered <= $l.count
          then "\($l.covered) \($l.count)" else "invalid" end
      end' "$out/cov.json") || {
    echo "coverage-critical: $path: the cargo llvm-cov report is not valid JSON" >&2
    failed=1
    continue
  }
  case $counts in
    none) echo "coverage-critical: $path matched no measured file (check the path and the selection)" >&2; failed=1; continue ;;
    many) echo "coverage-critical: $path matches more than one measured file (give a longer path)" >&2; failed=1; continue ;;
    invalid) echo "coverage-critical: $path: the report's line counts are missing or invalid (want whole numbers, covered <= count)" >&2; failed=1; continue ;;
  esac
  # Belt and braces: only two whole numbers reach the comparison.
  case $counts in
    *[!0-9' ']* | ' '* | *' ' | *' '*' '*) echo "coverage-critical: $path: unexpected line counts '$counts'" >&2; failed=1; continue ;;
  esac
  result=$(echo "$counts" | awk -v want="$min" '{
    if ($2 == 0) print "empty"
    else printf "%s %.1f\n", ($1 * 100 >= want * $2 ? "ok" : "low"), 100 * $1 / $2 }')
  case $result in
    empty) echo "coverage-critical: $path has no lines to measure" >&2; failed=1 ;;
    "ok "*) echo "coverage-critical: $path ${result#ok }% (min $min) ok" ;;
    *)
      echo "coverage-critical: $path ${result#low }% is below its minimum $min" >&2
      failed=1
      ;;
  esac
done < "$list"

[ "$checked" -gt 0 ] || { echo "coverage-critical: $list lists no modules" >&2; exit 1; }
exit "$failed"
