#!/bin/sh
# Coverage gate, run by `make test` after it writes the profiles.
#   COVERAGE_MIN  minimum % over coverage.out (all of ./internal/..., every
#                 package's tests together). Default 80.
#   CRITICAL      space-separated path:percent pairs, e.g. "internal/billing:95".
#                 Required: an empty list fails, so the bar cannot switch off.
#                 Each is checked against coverage-<path with / as ->.out, which
#                 holds that package's own tests and only its own statements
#                 (no -coverpkg), so the whole profile is counted. ".:95" is
#                 the module's root package.
# Coverage is covered statements / statements, each block counted once.
set -eu

cd "$(dirname "$0")/.."
minimum="${COVERAGE_MIN:-80}"

# counts PROFILE prints "<covered> <total>" statements for the profile. A block
# listed twice is counted once, and is covered if any copy ran.
counts() {
  awk '
    /^mode:/ { next }
    {
      statements[$1] = $2
      if ($3 > 0) ran[$1] = 1
    }
    END {
      for (block in statements) {
        total += statements[block]
        if (block in ran) covered += statements[block]
      }
      print covered + 0, total + 0
    }
  ' "$1"
}

# check NAME COVERED TOTAL MINIMUM fails when COVERED/TOTAL < MINIMUM percent.
check() {
  if [ "$3" -eq 0 ]; then
    echo "FAIL: $1 has no statements in its coverage profile" >&2
    return 1
  fi
  tenths=$(($2 * 1000 / $3))
  echo "$1: $2 of $3 statements = $((tenths / 10)).$((tenths % 10))% (minimum $4%)"
  if [ $(($2 * 100)) -lt $(($4 * $3)) ]; then
    echo "FAIL: $1 coverage is below $4%" >&2
    return 1
  fi
}

require() {
  if [ ! -f "$1" ]; then
    echo "coverage-gate: $1 not found; run 'make test' first" >&2
    exit 1
  fi
}

status=0
require coverage.out
set -- $(counts coverage.out)
check "total" "$1" "$2" "$minimum" || status=1

checked=0
for entry in ${CRITICAL:-}; do
  checked=$((checked + 1))
  pkg=${entry%%:*}
  pct=${entry##*:}
  profile="coverage-$(echo "$pkg" | tr '/' '-').out"
  require "$profile"
  set -- $(counts "$profile")
  check "$pkg (own tests)" "$1" "$2" "$pct" || status=1
done
if [ "$checked" -eq 0 ]; then
  echo "coverage-gate: CRITICAL is empty; set it in the Makefile and export it" >&2
  exit 1
fi

exit $status
