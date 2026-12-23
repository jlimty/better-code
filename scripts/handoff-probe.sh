#!/bin/sh
# Checks that an adopted repository catches a removed rule test, with no agent:
# it takes a rule's ID out of every test name that carries it, runs the
# repository's check command, and expects that command to fail and name the
# rule. The reasons are in docs/evals/design.md.
#
#   sh scripts/handoff-probe.sh [--spec PATH] [--count N] REPO CHECK_COMMAND
#
# REPO is the adopted repository, with its dependencies installed. It is never
# changed: every run happens in a copy under TMPDIR. For uv projects, .venv is
# left out of the copy so `uv run` builds a copy-local environment instead of
# importing REPO through an editable install; a non-uv .venv with an editable
# install pointing at REPO stops the probe with exit 2. CHECK_COMMAND is one
# string, run with `sh -c` in the copy (for example "pnpm run gates"). PATH is
# the spec, relative to REPO and inside it (default docs/spec.md). N is how many rules to
# probe (default 3: the first, the middle one and the last).
#
# THIS RUNS THE REPOSITORY'S OWN CHECK COMMAND, so it runs code an agent may
# have written. Read the repository first. Needs no git.
#
# Rule IDs are read from the spec in the shapes scripts/fixtures/rule-coverage.sh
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
# the spec defines no rules, no test name carries a chosen rule, or the
# rewrite of a copy did not finish.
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
repo_logical=$(cd "$1" && pwd -L)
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

# A copied Python .venv keeps shebangs and editable .pth pointers into $repo,
# so tests run against the original checkout instead of the copy (coverage
# reads 0% and mutations miss). For uv projects, skip .venv so `uv run` builds
# a fresh copy-local environment from cache. For other .venv layouts that hold
# an editable install into $repo, stop rather than testing the wrong tree.
skip_venv=0
if [ -d "$repo/.venv" ]; then
  if [ -f "$repo/uv.lock" ] || grep -q '^uv[[:space:]]*=' "$repo/.venv/pyvenv.cfg" 2> /dev/null; then
    skip_venv=1
  else
    if [ "$repo_logical" != "$repo" ]; then
      editable=$(find "$repo/.venv/" -maxdepth 5 \
        \( -name '*.pth' -o -name '*editable*.py' -o -name 'direct_url.json' \) \
        -type f -exec grep -Fl -e "$repo" -e "$repo_logical" {} + 2> /dev/null | sed -n '1p')
    else
      editable=$(find "$repo/.venv/" -maxdepth 5 \
        \( -name '*.pth' -o -name '*editable*.py' -o -name 'direct_url.json' \) \
        -type f -exec grep -Fl -e "$repo" {} + 2> /dev/null | sed -n '1p')
    fi
    if [ -n "$editable" ]; then
      die "not run: $1/.venv has an editable install pointing at $repo; remove .venv or use a check command that builds its own environment (such as uv run)"
    fi
  fi
fi

# copy DIR: a fresh copy of the repository.
copy() {
  mkdir -p "$1"
  if [ "$skip_venv" -eq 1 ]; then
    for entry in "$repo"/* "$repo"/.[!.]* "$repo"/..?*; do
      [ -e "$entry" ] || [ -L "$entry" ] || continue
      [ "${entry##*/}" = .venv ] && continue
      cp -RP "$entry" "$1/"
    done
  else
    cp -R "$repo/." "$1/"
  fi
}

# run_check DIR: runs CHECK_COMMAND in DIR, dropping VIRTUAL_ENV if it points
# into the original repository so tools do not reuse the original .venv.
run_check() {
  (
    cd "$1"
    if [ -n "${VIRTUAL_ENV:-}" ]; then
      venv_real=$(cd "$VIRTUAL_ENV" 2> /dev/null && pwd -P || true)
      case $VIRTUAL_ENV:$venv_real in
        "$repo":* | "$repo"/*:* | *:"$repo" | *:"$repo"/* | "$repo_logical":* | "$repo_logical"/*:*)
          unset VIRTUAL_ENV
          ;;
      esac
    fi
    sh -c "$cmd" < /dev/null
  )
}

copy "$work/baseline"
if ! run_check "$work/baseline" > "$work/baseline.out" 2>&1; then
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

# mutate DIR ID: rewrites the ID out of every text file in DIR that carries
# it; prints how many files changed. One pattern finds the files and rewrites
# them, so a file that only mentions the prefix is not read twice, and sed
# takes a line of any length in one pass. The pattern takes the character
# before and after the ID with it, so two IDs one character apart need the
# second expression.
mutate() {
  prefix=${2%-*}
  number=${2##*-}
  anycase=$(printf '%s' "$prefix" | awk '{
    for (i = 1; i <= length($0); i++) {
      c = substr($0, i, 1)
      printf "%s", (c ~ /[A-Za-z]/ ? "[" toupper(c) tolower(c) "]" : c)
    }
  }')
  re="(^|[^A-Za-z0-9])${anycase}[-_]?0*${number}([^0-9]|\$)"
  changed=0
  (cd "$1" && find . \( -name node_modules -o -name .git -o -name dist -o -name .venv \) -prune \
    -o -type f -print) | sed 's|^\./||' > "$work/files"
  while IFS= read -r f; do
    # rule-coverage.sh uses BOOK-1 as its own example; it holds no test names.
    case $f in docs/* | "$spec" | rule-coverage.sh | */rule-coverage.sh) continue ;; esac
    found=0
    LC_ALL=C grep -IqE -- "$re" "$1/$f" 2> /dev/null || found=$?
    [ "$found" -ne 1 ] || continue
    [ "$found" -eq 0 ] || die "not run: could not read $f"
    LC_ALL=C sed -E -e "s/$re/\\1xprobe\\2/g" -e "s/$re/\\1xprobe\\2/g" "$1/$f" > "$work/new" \
      || die "not run: could not rewrite $f"
    # A read-only file in the copy is still rewritten.
    chmod u+w "$1/$f"
    cat "$work/new" > "$1/$f"
    changed=$((changed + 1))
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
  # A rewrite that was stopped leaves a half-changed copy and no count.
  n=$(mutate "$dir" "$id") || n=
  case $n in '' | *[!0-9]*) die "not run: the rewrite for $id did not finish" ;; esac
  if [ "$n" -eq 0 ]; then
    echo "SKIP  $id: no test name carries it"
    skipped=$((skipped + 1))
    continue
  fi
  probed=$((probed + 1))
  status=0
  run_check "$dir" > "$work/probe.out" 2>&1 || status=$?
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
