#!/bin/sh
# Coverage gate, run by `make test` after it writes the profiles.
#   COVERAGE_MIN  minimum % over coverage.out (all of ./internal/..., every
#                 package's tests together). Default 80.
#   CRITICAL      space-separated path:percent pairs, e.g. "internal/billing:95".
#                 Required: an empty list fails, so the bar cannot switch off.
#                 The Nth entry is checked against coverage-critical-N.out,
#                 which `make test` writes in the same order from that
#                 package's own tests and only its own statements (no
#                 -coverpkg), so the whole profile is counted. Numbered files
#                 keep two paths apart that a name built from the path would
#                 merge (internal/a/b and internal/a-b). ".:95" is the
#                 module's root package. In a new repository (no
#                 COVERAGE_BASELINE) each critical bar must be above
#                 COVERAGE_MIN, or it is no higher bar (100 when COVERAGE_MIN
#                 is 100).
#   COVERAGE_BASELINE  an adopted repository's per-file baseline, e.g.
#                 scripts/coverage-baseline.txt. When set, new executable code
#                 must be tested too: a file the baseline lacks (a new file)
#                 needs NEW_CODE_MIN % of its statements covered (default 80),
#                 and a file it lists may not have more uncovered statements
#                 than it had (an edit adds no untested code). The figures come
#                 from coverage.out, built from the working tree, so
#                 uncommitted changes count and no git history is needed
#                 (shallow clones and squashed copies work the same). A missing
#                 or malformed baseline (a bad line, a file listed twice, more
#                 uncovered than statements) fails. Lines, by profile path:
#                   <file> <uncovered> <statements>
#                   exempt <file> <reason>      (the reason is required)
#                 `sh scripts/coverage-gate.sh --write-baseline` writes it from
#                 coverage.out. With no baseline yet it records every file as
#                 it stands, legacy code below the bar included; a baseline
#                 that git's HEAD holds but the working tree lacks was deleted,
#                 and is not written afresh. A rewrite keeps
#                 exempt lines and runs only when the check passes, so a listed
#                 file's count can only go down. An empty or malformed profile
#                 writes nothing, and a failed write leaves the old file.
#                 Limits: a listed file is held to its uncovered count, not a
#                 percentage, so an edit that also tests old code in that file
#                 can add untested statements; only a file the baseline lacks
#                 is held to NEW_CODE_MIN. A baseline deleted in a commit, or
#                 where there is no git, is written as a first one: review
#                 every change to the baseline file.
# Coverage is covered statements / statements, each block counted once.
set -eu

cd "$(dirname "$0")/.."
minimum="${COVERAGE_MIN:-80}"
baseline="${COVERAGE_BASELINE:-}"
new_min="${NEW_CODE_MIN:-80}"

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

# file_counts PROFILE prints "<file> <uncovered> <statements>" per source file,
# blocks counted as in counts, unsorted. A malformed block line or a profile
# with no blocks fails (exit 2), so a broken run cannot pass or write a baseline.
file_counts() {
  awk '
    /^mode:/ { next }
    NF != 3 || $1 !~ /^[^ \t]+:[0-9]+\.[0-9]+,[0-9]+\.[0-9]+$/ || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ {
      printf "coverage-gate: coverage.out line %d is malformed: %s\n", FNR, $0 > "/dev/stderr"
      bad = 1
      exit
    }
    {
      statements[$1] = $2
      if ($3 > 0) ran[$1] = 1
    }
    END {
      if (bad) exit 2
      for (block in statements) {
        file = block
        sub(/:[^:]*$/, "", file)
        total[file] += statements[block]
        if (!(block in ran)) missed[file] += statements[block]
      }
      for (file in total) { print file, missed[file] + 0, total[file]; files++ }
      if (!files) {
        print "coverage-gate: coverage.out has no blocks" > "/dev/stderr"
        exit 2
      }
    }
  ' "$1"
}

# new_code COUNTS checks file_counts output against the baseline. With a
# second argument "write" it prints the new baseline body instead.
new_code() {
  awk -v min="$new_min" -v base="$baseline" -v mode="${2:-check}" '
    FILENAME == ARGV[1] {
      if ($0 ~ /^[ \t]*(#|$)/) next
      if ($1 == "exempt" && NF >= 3) file = $2
      else if (NF == 3 && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $2 + 0 <= $3 + 0) file = $1
      else {
        printf "coverage-gate: %s line %d is malformed: %s\n", base, FNR, $0 > "/dev/stderr"
        bad = 1
        next
      }
      if (file in seen) {
        printf "coverage-gate: %s line %d lists %s again (first on line %d)\n", base, FNR, file, seen[file] > "/dev/stderr"
        bad = 1
        next
      }
      seen[file] = FNR
      if ($1 == "exempt") { exempt[file] = 1; exempts = exempts $0 "\n" } else known[file] = $2
      next
    }
    bad { exit }
    $1 in exempt { next }
    mode == "write" { body = body $0 "\n"; next }
    $1 in known {
      if ($2 > known[$1]) {
        printf "FAIL: %s new code coverage: %d of %d statements uncovered, above the %d in the adopted baseline; test the new code\n", $1, $2, $3, known[$1]
        failed++
      }
      next
    }
    {
      added++
      if ($3 > 0 && ($3 - $2) * 100 < min * $3) {
        tenths = int(($3 - $2) * 1000 / $3)
        printf "FAIL: %s is new code and its coverage is %d of %d statements = %d.%d%%, below the %d%% minimum for new code\n", $1, $3 - $2, $3, int(tenths / 10), tenths % 10, min
        failed++
      }
    }
    END {
      if (bad) exit 2
      if (mode == "write") { printf "%s%s", exempts, body; exit 0 }
      printf "new code: %d files not in %s, %d failed\n", added + 0, base, failed + 0
      exit (failed > 0)
    }
  ' "$basefile" "$1"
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
if [ -n "$baseline" ]; then
  basefile=$baseline
  if [ ! -f "$baseline" ]; then
    if [ "${1:-}" != --write-baseline ]; then
      echo "coverage-gate: COVERAGE_BASELINE $baseline not found; write it with --write-baseline when adopting" >&2
      exit 1
    fi
    # A first write records every file as it stands. A baseline that HEAD
    # holds was deleted, and writing it afresh would accept untested new code.
    if git cat-file -e "HEAD:./$baseline" 2> /dev/null; then
      echo "coverage-gate: $baseline is committed but missing; restore it (git checkout -- $baseline) and rewrite from that" >&2
      exit 1
    fi
    basefile=/dev/null
  fi
  # An explicit template: without one, macOS mktemp ignores TMPDIR, and the
  # gate fails where only TMPDIR is writable (sandboxes, some CI runners).
  per_file=$(mktemp "${TMPDIR:-/tmp}/coverage-gate.XXXXXX")
  new=
  trap 'rm -f "$per_file" "$per_file.raw" ${new:+"$new"}' EXIT
  if ! file_counts coverage.out > "$per_file.raw"; then
    rm -f "$per_file.raw"
    echo "coverage-gate: cannot count coverage.out per file; nothing checked or written" >&2
    exit 1
  fi
  LC_ALL=C sort "$per_file.raw" > "$per_file"
  rm -f "$per_file.raw"
  if [ "${1:-}" = --write-baseline ]; then
    # The first write records every file as it stands, legacy code below the
    # bar included; a rewrite runs only when new code passes the existing one.
    if [ "$basefile" != /dev/null ] && ! new_code "$per_file" > /dev/null; then
      echo "coverage-gate: new code fails $baseline; not rewritten" >&2
      exit 1
    fi
    new=$(mktemp "$baseline.XXXXXX")
    if ! {
      echo "# Per-file coverage baseline for scripts/coverage-gate.sh: <file> <uncovered> <statements>."
      echo "# Rewrite with --write-baseline as coverage rises; exempt lines need a reason."
      new_code "$per_file" write
    } > "$new"; then
      echo "coverage-gate: could not build $baseline; not written" >&2
      exit 1
    fi
    chmod 644 "$new"
    mv "$new" "$baseline"
    new=
    echo "coverage-gate: wrote $baseline"
    exit 0
  fi
  new_code "$per_file" || status=1
elif [ "${1:-}" = --write-baseline ]; then
  echo "coverage-gate: --write-baseline needs COVERAGE_BASELINE" >&2
  exit 1
fi

set -- $(counts coverage.out)
check "total" "$1" "$2" "$minimum" || status=1

checked=0
for entry in ${CRITICAL:-}; do
  checked=$((checked + 1))
  pkg=${entry%%:*}
  pct=${entry##*:}
  if [ -z "$baseline" ] && { [ "$pct" -lt "$minimum" ] || { [ "$pct" -eq "$minimum" ] && [ "$minimum" -lt 100 ]; }; }; then
    echo "coverage-gate: the critical bar for $pkg ($pct%) must be above the total minimum ($minimum%)" >&2
    status=1
  fi
  profile="coverage-critical-$checked.out"
  require "$profile"
  set -- $(counts "$profile")
  check "$pkg (own tests)" "$1" "$2" "$pct" || status=1
done
if [ "$checked" -eq 0 ]; then
  echo "coverage-gate: CRITICAL is empty; set it in the Makefile and export it" >&2
  exit 1
fi

exit $status
