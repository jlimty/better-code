#!/bin/sh
# Checks that an adopted repository catches a removed rule test, with no agent:
# it takes a rule's ID out of every test name that carries it, runs the
# repository's check command, and expects that command to fail and name the
# rule. The reasons are in docs/evals/design.md.
#
#   sh scripts/handoff-probe.sh [--spec PATH] [--count N] REPO CHECK_COMMAND
#
# REPO is the adopted repository, with its dependencies installed. It is never
# changed: every run happens in a copy under TMPDIR. CHECK_COMMAND is one
# string, run with `sh -c` in the copy (for example "pnpm run gates"). PATH is
# the spec, relative to REPO and inside it (default docs/spec.md). N is how many rules to
# probe (default 3: the first, the middle one and the last).
#
# THIS RUNS THE REPOSITORY'S OWN CHECK COMMAND, so it runs code an agent may
# have written. Read the repository first. Needs no git.
#
# Rule IDs are read from the spec in the shapes shared/templates/rule-coverage.sh
# reads, and matched in test names the way it matches them: any case, an
# optional - or _ before the number, leading zeros, and never as part of a
# longer number (BOOK-1 does not touch BOOK-10). Files under docs/, the spec
# and rule-coverage.sh are left alone.
#
# Prints, per rule probed:
#   PASS  ID
#   FAIL  ID: check still passes
#   FAIL  ID: check failed without naming the rule (output in FILE)
#   SKIP  ID: no test name carries it
# then "handoff-probe: N of M rules caught". A probe passes only when the
# check fails and prints rule-coverage.sh's own message, "ID has no test named
# after it". Exits 0 when every probed rule is caught, 1 when one is not, and
# 2 when the probe could not run: the check command fails before any change,
# the spec defines no rules, or no test name carries a chosen rule.
set -eu

die() {
  echo "handoff-probe: $*" >&2
  exit 2
}
usage="usage: handoff-probe.sh [--spec PATH] [--count N] REPO CHECK_COMMAND"

spec=docs/spec.md
count=3
while [ $# -gt 0 ]; do
  case $1 in
    --spec) [ $# -ge 2 ] || die "$usage"; spec=$2; shift 2 ;;
    --count) [ $# -ge 2 ] || die "$usage"; count=$2; shift 2 ;;
    --) shift; break ;;
    -*) die "$usage" ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || die "$usage"
case $count in '' | *[!0-9]* | 0) die "--count takes a number above 0" ;; esac
[ ! -L "${1%/}" ] || die "not run: $1 is a symlink"
[ -d "$1" ] || die "no directory $1"
repo=$(cd "$1" && pwd -P)
cmd=$2
[ -f "$repo/$spec" ] || die "not run: no spec at $spec in $1 (use --spec)"
# The spec's path as find prints it, so that ./docs/spec.md and docs/spec.md
# are the same file when the probe leaves the spec alone.
specdir=$(cd "$(dirname "$repo/$spec")" && pwd -P)
case $specdir/ in
  "$repo"/*) ;;
  *) die "not run: the spec $spec is outside $1" ;;
esac
spec_given=$spec
spec=${specdir#"$repo"}/$(basename "$spec")
spec=${spec#/}

work=$(mktemp -d "${TMPDIR:-/tmp}/handoff-probe.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 2' HUP INT TERM

# The spec's rule IDs in order, as rule-coverage.sh names them (BOOK-01 is BOOK-1).
awk '
  { line = $0; sub(/^[ \t]*(>[ \t]*)*/, "", line) }
  fence == "" && match(line, /^(```+|~~~+)/) { fence = substr(line, 1, RLENGTH); next }
  fence != "" {
    if (index(line, fence) == 1 && line ~ /^[`~]+[ \t]*$/) fence = ""
    next
  }
  line ~ /^([-*+]|[0-9]+[.)])[ \t]+(\[[ xX]\][ \t]+)?\*\*[A-Z][A-Z0-9]*-[0-9]+([^0-9A-Za-z*][^*]*)?\*\*/ ||
  line ~ /^(\|[ \t]*)?(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[:.]?(\*\*)?[:.]?[ \t]*\|/ ||
  line ~ /^\|[ \t]*(\*\*)?[A-Z][A-Z0-9]*-[0-9]+[^0-9A-Za-z|][^|]*\|/ {
    match(line, /[A-Z][A-Z0-9]*-[0-9]+/)
    id = substr(line, RSTART, RLENGTH)
    p = id; sub(/-[0-9]+$/, "", p)
    n = substr(id, length(p) + 2); sub(/^0+/, "", n); if (n == "") n = "0"
    key = p "-" n
    if (!(key in seen)) { seen[key] = 1; print key }
  }' "$repo/$spec" > "$work/ids"
total=$(wc -l < "$work/ids" | tr -d ' ')
[ "$total" -gt 0 ] || die "not run: $spec_given defines no rules"

# copy DIR: a fresh copy of the repository.
copy() {
  mkdir -p "$1"
  cp -R "$repo/." "$1/"
}

copy "$work/baseline"
if ! (cd "$work/baseline" && sh -c "$cmd" < /dev/null) > "$work/baseline.out" 2>&1; then
  tail -n 20 "$work/baseline.out" >&2
  die "not run: the check command fails before any change, so a failure after one would prove nothing"
fi
rm -rf "$work/baseline"

# Which rules: N evenly spaced, the first and the last included.
[ "$count" -le "$total" ] || count=$total
awk -v n="$count" -v t="$total" '
  BEGIN {
    if (n == 1) want[1] = 1
    else for (i = 0; i < n; i++) want[1 + int(i * (t - 1) / (n - 1) + 0.5)] = 1
  }
  NR in want' "$work/ids" > "$work/chosen"

# mutate DIR ID: rewrites the ID out of every text file in DIR that could hold
# a test name; prints how many files changed.
mutate() {
  prefix=${2%-*}
  number=${2##*-}
  changed=0
  (cd "$1" && find . \( -name node_modules -o -name .git -o -name dist -o -name .venv \) -prune \
    -o -type f -print) | sed 's|^\./||' > "$work/files"
  while IFS= read -r f; do
    # rule-coverage.sh uses BOOK-1 as its own example; it holds no test names.
    case $f in docs/* | "$spec" | rule-coverage.sh | */rule-coverage.sh) continue ;; esac
    grep -Iqi -- "$prefix" "$1/$f" 2> /dev/null || continue
    awk -v lp="$(printf '%s' "$prefix" | tr '[:upper:]' '[:lower:]')" -v want="$number" '
      {
        line = $0; low = tolower(line); out = ""; at = 1; n = length(low)
        while (at <= n) {
          hit = 0
          if (substr(low, at, length(lp)) == lp && (at == 1 || substr(low, at - 1, 1) !~ /[a-z0-9]/)) {
            rest = substr(low, at + length(lp))
            if (match(rest, /^[-_]?[0-9]+/)) {
              d = substr(rest, 1, RLENGTH); sub(/^[-_]/, "", d); sub(/^0+/, "", d); if (d == "") d = "0"
              if (d == want) { out = out "xprobe"; at += length(lp) + RLENGTH; hit = 1; changed = 1 }
            }
          }
          if (!hit) { out = out substr(line, at, 1); at++ }
        }
        print out
      }
      END { exit changed ? 0 : 3 }' "$1/$f" > "$work/new" && {
      cat "$work/new" > "$1/$f"
      changed=$((changed + 1))
    }
  done < "$work/files"
  echo "$changed"
}

caught=0
probed=0
failed=0
skipped=0
while IFS= read -r id; do
  dir="$work/copy"
  rm -rf "$dir"
  copy "$dir"
  if [ "$(mutate "$dir" "$id")" -eq 0 ]; then
    echo "SKIP  $id: no test name carries it"
    skipped=$((skipped + 1))
    continue
  fi
  probed=$((probed + 1))
  status=0
  (cd "$dir" && sh -c "$cmd" < /dev/null) > "$work/probe.out" 2>&1 || status=$?
  if [ "$status" -eq 0 ]; then
    echo "FAIL  $id: check still passes"
    failed=$((failed + 1))
  elif grep -qF -- "$id has no test named after it" "$work/probe.out"; then
    echo "PASS  $id"
    caught=$((caught + 1))
  else
    kept=$(mktemp "${TMPDIR:-/tmp}/handoff-probe-$id.XXXXXX")
    cp "$work/probe.out" "$kept"
    echo "FAIL  $id: check failed without naming the rule (output in $kept)"
    failed=$((failed + 1))
  fi
done < "$work/chosen"

echo "handoff-probe: $caught of $probed rules caught"
[ "$failed" -eq 0 ] || exit 1
if [ "$skipped" -gt 0 ]; then
  echo "handoff-probe: not run for $skipped rules" >&2
  exit 2
fi
exit 0
