#!/bin/sh
# Deletes the package and build caches, installed dependencies and temp
# files from the directories `claude plugin eval --keep-temp` kept, once the
# eval has graded its runs.
#
#   sh scripts/eval-clean.sh RESULT_JSON
#
# RESULT_JSON is the eval's --json output. For every run of every arm, the
# kept directory is two levels above the run's tracePath, and the run's home
# is <kept>/sealed/home. The sandbox lets an agent read and write only that
# home, so each run gets its own Go build and module caches (a few hundred MB
# per Go run), the seeded npm or uv cache and npm copy, and other tools'
# caches; nothing outside the home could be shared with it. This deletes
# home/Library/Caches, home/go, home/.npm, home/.cache and home/.local/lib,
# the run's temp folder (<kept>/sealed/tmp), and from the workspace the
# dependencies the agent installed and tool caches (node_modules, .venv,
# __pycache__, .mypy_cache, .ruff_cache, .pytest_cache): the gate check in CI
# installs its own, as scripts/eval-agent.sh assumes for its runs.
#
# Kept: the rest of the workspace (home/cwd, which scripts/eval-collect.sh
# copies for the gate check), the trace and the rest of <kept>/out, and
# <kept>/config.
# A path whose own name or any parent below <kept> is a symlink is skipped:
# the agent could point one at a host folder.
set -eu

die() {
  echo "eval-clean: $*" >&2
  exit 1
}

[ $# -eq 1 ] || die "usage: eval-clean.sh RESULT_JSON"
result=$1
[ -f "$result" ] || die "no such file: $result"

# linked BASE REL: true if BASE/REL or any parent of it below BASE is a symlink.
linked() {
  p=$1
  rest=$2
  while [ -n "$rest" ]; do
    p=$p/${rest%%/*}
    [ ! -L "$p" ] || return 0
    case $rest in */*) rest=${rest#*/} ;; *) rest= ;; esac
  done
  return 1
}

# drop BASE REL: delete BASE/REL unless it or a parent below BASE is a symlink.
drop() {
  [ -e "$1/$2" ] || [ -L "$1/$2" ] || return 0
  if linked "$1" "$2"; then
    echo "eval-clean: skipping $1/$2: a symlink" >&2
    return 0
  fi
  # Go writes its module cache read-only.
  chmod -R u+w "$1/$2" 2> /dev/null || true
  rm -rf "${1:?}/$2"
}

list=$(mktemp)
trap 'rm -f "$list"' EXIT
jq -r '[.cases[].arms[]?[]?.tracePath // empty] | unique[]' "$result" > "$list"

cleaned=0
freed=0
while IFS= read -r trace; do
  kept=$(dirname "$(dirname "$trace")")
  # Only a directory laid out as the eval tool keeps one: <kept>/out holding
  # the trace, and <kept>/sealed. Anything else in RESULT_JSON is not touched.
  if [ "$(basename "$(dirname "$trace")")" != out ] || [ ! -f "$trace" ] \
    || [ -L "$kept" ] || [ -L "$kept/out" ] || [ ! -d "$kept/sealed" ] || [ -L "$kept/sealed" ]; then
    echo "eval-clean: skipping $trace: not in a kept eval directory" >&2
    continue
  fi
  if [ -d "$kept/sealed" ] && [ ! -r "$kept/sealed" ]; then
    # The documented way to open a kept directory (as in eval-collect.sh).
    chmod 700 "$kept" "$kept/sealed"
  fi
  before=$(du -sk "$kept" 2> /dev/null | cut -f1)
  drop "$kept" sealed/tmp
  if linked "$kept" sealed/home; then
    echo "eval-clean: skipping $kept/sealed/home: a symlink" >&2
  elif [ -d "$kept/sealed/home" ]; then
    home=$kept/sealed/home
    for rel in Library/Caches go .npm .cache .local/lib; do
      drop "$home" "$rel"
    done
    # find does not follow symlinks, and -type d matches no symlink.
    if [ -d "$home/cwd" ] && [ ! -L "$home/cwd" ]; then
      find "$home/cwd" -type d \( -name node_modules -o -name .venv -o -name __pycache__ \
        -o -name .mypy_cache -o -name .ruff_cache -o -name .pytest_cache \) -prune \
        -exec sh -c 'chmod -R u+w "$@"; rm -rf "$@"' sh {} +
    fi
  fi
  after=$(du -sk "$kept" 2> /dev/null | cut -f1)
  freed=$((freed + ${before:-0} - ${after:-0}))
  cleaned=$((cleaned + 1))
done < "$list"
echo "eval-clean: $cleaned kept runs, $((freed / 1024)) MB deleted"
