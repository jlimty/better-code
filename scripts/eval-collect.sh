#!/bin/sh
# Copies the projects agents built in an eval's with-skill arm out of the
# directories `claude plugin eval --keep-temp` kept.
#
#   sh scripts/eval-collect.sh RESULT_JSON OUT_DIR
#
# RESULT_JSON is the eval's --json output. For case C, with-skill run i
# (1-based), the agent's workspace is <kept>/sealed/home/cwd, where <kept> is
# two levels above the run's tracePath. It is copied to OUT_DIR/runs/C/i/
# without any .git directories, and OUT_DIR/runs/manifest.json lists every
# copy as {"id": "C-i", "path": "runs/C/i"}.
#
# EVAL_COLLECT_ARMS (default "with") lists the arms to collect, space
# separated: "with without" also collects the no-skill baseline runs of
# `make eval-full`, as runs/C/without-i with id C-without-i, so CI grades the
# baseline's work too.
#
# Nothing from a workspace is run, sourced or entered: it is agent-written
# code, and runs only on CI runners (see scripts/eval-push.sh).
set -eu

die() {
  echo "eval-collect: $*" >&2
  exit 1
}

[ $# -eq 2 ] || die "usage: eval-collect.sh RESULT_JSON OUT_DIR"
result=$1
out=$2
[ -f "$result" ] || die "no such file: $result"
[ ! -e "$out/runs" ] || die "$out/runs already exists"
mkdir -p "$out/runs"

list=$(mktemp)
trap 'rm -f "$list"' EXIT
arms=${EVAL_COLLECT_ARMS:-with}
for arm in $arms; do
  case "$arm" in with | without) ;; *) die "EVAL_COLLECT_ARMS: unknown arm '$arm' (with, without)" ;; esac
done
jq -r --arg arms "$arms" '($arms | split(" ") | map(select(. != ""))) as $want
  | .cases[] | .name as $c | .arms as $a | $want[] | . as $arm | ($a[$arm] // []) | to_entries[]
  | [$c, (if $arm == "with" then "" else $arm + "-" end) + (.key + 1 | tostring), (.value.tracePath // "")] | @tsv' "$result" > "$list"

manifest='[]'
tab=$(printf '\t')
while IFS="$tab" read -r case run trace; do
  id="$case-$run"
  if [ -z "$trace" ]; then
    echo "eval-collect: skipping $id: the run has no trace (it errored or timed out)" >&2
    continue
  fi
  kept=$(dirname "$(dirname "$trace")")
  if [ -d "$kept/sealed" ] && [ ! -r "$kept/sealed" ]; then
    # The documented way to open a kept directory.
    chmod 700 "$kept" "$kept/sealed"
  fi
  ws="$kept/sealed/home/cwd"
  # The agent could replace its workspace (or home) with a symlink to a host
  # path; cp would follow it and the gate check would push host files.
  if [ -L "$kept/sealed/home" ] || [ -L "$ws" ]; then
    echo "eval-collect: skipping $id: the workspace is a symlink" >&2
    continue
  fi
  if [ ! -d "$ws" ]; then
    echo "eval-collect: skipping $id: no workspace at $ws" >&2
    continue
  fi
  dest="$out/runs/$case/$run"
  mkdir -p "$dest"
  cp -R "$ws/." "$dest/"
  find "$dest" -name .git -prune -exec rm -rf {} +
  manifest=$(printf '%s' "$manifest" | jq -c --arg id "$id" --arg p "runs/$case/$run" '. + [{id: $id, path: $p}]')
done < "$list"

[ "$manifest" != '[]' ] || die "nothing collected from $result"
printf '%s\n' "$manifest" > "$out/runs/manifest.json"
echo "eval-collect: $(printf '%s' "$manifest" | jq length) projects in $out/runs"
