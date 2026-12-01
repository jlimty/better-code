#!/bin/sh
# Fixture tests for the eval scripts (eval-collect, eval-deps, eval-report,
# eval-push's dry run). Each case builds its own fixture, runs one script, and
# prints PASS or FAIL. Exits 1 if any case failed. Nothing here calls Claude or
# GitHub. Run from anywhere: sh scripts/test-eval-scripts.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
COLLECT="$here/eval-collect.sh"
work=$(mktemp -d)
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
failures=0

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2"; failures=$((failures + 1)); }

# --- eval-collect ---

# make_kept DIR: a kept run directory as `claude plugin eval --keep-temp`
# leaves it, with the agent's workspace sealed (mode 000).
make_kept() {
  mkdir -p "$1/out" "$1/sealed/home/cwd/sub dir" "$1/sealed/home/cwd/.git"
  : > "$1/out/trace.jsonl"
  printf '# agents\n' > "$1/sealed/home/cwd/AGENTS.md"
  printf 'x\n' > "$1/sealed/home/cwd/sub dir/file with space.txt"
  printf 'ref: refs/heads/main\n' > "$1/sealed/home/cwd/.git/HEAD"
  chmod 000 "$1/sealed"
}

# make_result DIR: DIR/result.json with case a (one with-run, one baseline run)
# and case b (an errored with-run, then a good one).
make_result() {
  for k in a-with a-without b-with; do make_kept "$1/$k"; done
  jq -n --arg d "$1" '{partial: true, cases: [
    {name: "a", arms: {with: [{tracePath: ($d + "/a-with/out/trace.jsonl")}],
                       without: [{tracePath: ($d + "/a-without/out/trace.jsonl")}]}},
    {name: "b", arms: {with: [{tracePath: null},
                              {tracePath: ($d + "/b-with/out/trace.jsonl")}]}}]}' > "$1/result.json"
}

# collect NAME [OUT]: fixture + collect run; sets r, out, err, status.
collect() {
  r="$work/$1"
  mkdir -p "$r"
  make_result "$r"
  out=${2:-"$r/out"}
  status=0
  err=$(sh "$COLLECT" "$r/result.json" "$out" 2>&1 > /dev/null) || status=$?
}

collect collect_copies_with_arm_only
if [ "$status" -eq 0 ] && [ -f "$out/runs/a/1/AGENTS.md" ] \
  && [ "$(jq -c . "$out/runs/manifest.json")" = '[{"id":"a-1","path":"runs/a/1"},{"id":"b-2","path":"runs/b/2"}]' ] \
  && [ "$(find "$out/runs" -mindepth 2 -maxdepth 2 -type d | wc -l | tr -d ' ')" -eq 2 ]; then
  pass collect_copies_with_arm_only
else
  fail collect_copies_with_arm_only "status $status, err: $err"
fi

collect collect_unseals_sealed_dir
if [ "$status" -eq 0 ] && [ -f "$out/runs/b/2/AGENTS.md" ]; then
  pass collect_unseals_sealed_dir
else
  fail collect_unseals_sealed_dir "sealed workspace not copied: $err"
fi

collect collect_strips_git_dirs
if [ "$status" -eq 0 ] && [ -z "$(find "$out/runs" -name .git)" ]; then
  pass collect_strips_git_dirs
else
  fail collect_strips_git_dirs ".git left behind or collect failed: $err"
fi

collect collect_skips_run_without_workspace
if [ "$status" -eq 0 ] && echo "$err" | grep -q 'skipping b-1'; then
  pass collect_skips_run_without_workspace
else
  fail collect_skips_run_without_workspace "status $status, err: $err"
fi

collect collect_handles_spaces "$work/collect_handles_spaces/out dir"
if [ "$status" -eq 0 ] && [ -f "$out/runs/a/1/sub dir/file with space.txt" ]; then
  pass collect_handles_spaces
else
  fail collect_handles_spaces "status $status, err: $err"
fi

r="$work/collect_fails_when_nothing_collected"
mkdir -p "$r"
jq -n '{cases: [{name: "a", arms: {with: [{tracePath: null}]}}]}' > "$r/result.json"
if err=$(sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null); then
  fail collect_fails_when_nothing_collected "exited 0"
elif echo "$err" | grep -q '^eval-collect: .*nothing'; then
  pass collect_fails_when_nothing_collected
else
  fail collect_fails_when_nothing_collected "stderr does not say nothing was collected: $err"
fi

r="$work/collect_refuses_existing_runs"
mkdir -p "$r/out/runs"
make_result "$r"
if err=$(sh "$COLLECT" "$r/result.json" "$r/out" 2>&1 > /dev/null); then
  fail collect_refuses_existing_runs "exited 0"
elif echo "$err" | grep -q '^eval-collect: .*already exists'; then
  pass collect_refuses_existing_runs
else
  fail collect_refuses_existing_runs "stderr does not say runs/ already exists: $err"
fi

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
