#!/bin/sh
# Runs a skill's eval cases with Muse Code (`muse exec`) and grades them with
# scripts/muse-grade.py. `claude plugin eval` drives Claude Code only; this is
# the same cases and graders for Muse.
#
#   sh scripts/muse-eval.sh SKILL_DIR OUT_DIR
#
# Environment: MUSE_MODEL (default muse-wonder-1.0), MUSE_EFFORT (medium),
# EVAL_RUNS (1), EVAL_CASE (a shell glob over case names, default *),
# EVAL_JOBS (parallel runs, default 4), MUSE_GRADE_FLAGS (passed to the grader),
# EVAL_OPT_IN (1 also runs the cases that have an opt-in file; naming one in
# EVAL_CASE runs it too).
#
# For case C, run i, the agent's workspace is OUT_DIR/runs/C/i and its trace,
# prompt, timing and grade are in OUT_DIR/traces/C-i/. OUT_DIR/runs/manifest.json
# lists the workspaces in the layout scripts/eval-push.sh takes, so
# `sh scripts/eval-push.sh OUT_DIR` runs their gates in GitHub Actions.
#
# The skill is copied into each workspace's .agents/skills/ (Muse's project
# skills folder) and the run excludes your personal skills and rules from
# ~/.claude and ~/.codex. Muse's own sandbox stays on with its default network
# mode, which reaches package registries: unlike the Claude runs, the agent can
# download dependencies, so each case's scaffold runs without its offline
# cache-seeding line. Exits 1 if any run fails a grader.
set -eu

die() {
  echo "muse-eval: $*" >&2
  exit 1
}

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)

# One run: muse-eval.sh --one SKILL_DIR OUT_DIR CASE I
if [ "${1:-}" = --one ]; then
  skill_dir=$2 out=$3 case=$4 i=$5
  name=$(basename "$skill_dir")
  cdir=$root/evals/$name/$case
  ws=$out/runs/$case/$i
  td=$out/traces/$case-$i
  rm -rf "$ws" "$td"
  mkdir -p "$ws" "$td"
  if [ -f "$cdir/case.yaml" ]; then
    prompt=$(sed -n 's/^  prompt: "\(.*\)"$/\1/p' "$cdir/case.yaml")
    tmo=$(sed -n 's/^  timeout_seconds: *//p' "$cdir/case.yaml")
    scaffold=$(sed -n 's/^  scaffold_script: *//p' "$cdir/case.yaml")
  else
    prompt=$(awk 'n >= 2 { print } /^---$/ { n++ }' "$cdir/prompt.md" | sed '/./,$!d')
    tmo=$(sed -n 's/^timeout_seconds: *//p' "$cdir/prompt.md")
    scaffold=
  fi
  [ -n "$prompt" ] && [ -n "$tmo" ] || die "$case: no prompt or timeout_seconds"
  printf '%s\n' "$prompt" > "$td/prompt.txt"
  if [ -n "$scaffold" ]; then
    # $0 stays the scaffold's own path, so its dirname lookups still work.
    (cd "$ws" && sh -c "$(sed '/seed-[a-z]*-cache\.sh/d' "$cdir/$scaffold")" "$cdir/$scaffold")
  fi
  mkdir -p "$ws/.agents/skills"
  cp -R "$skill_dir" "$ws/.agents/skills/"

  start=$(date +%s)
  status=0
  (cd "$ws" && timeout "$tmo" muse exec --json \
    --model "${MUSE_MODEL:-muse-wonder-1.0}" --reasoning-effort "${MUSE_EFFORT:-medium}" \
    --trust-workspace --no-foreign-personal-context --approval-mode never \
    --disable-web-tools --user-input-auto-resolve --disable-request-user-input \
    --prompt-file "$td/prompt.txt") > "$td/trace.jsonl" 2> "$td/stderr.txt" || status=$?
  printf '{"case":"%s","run":%s,"exit":%s,"seconds":%s}\n' \
    "$case" "$i" "$status" "$(($(date +%s) - start))" > "$td/run.json"
  # shellcheck disable=SC2086
  python3 -I "$here/muse-grade.py" ${MUSE_GRADE_FLAGS:-} "$cdir/graders" "$ws" < "$td/trace.jsonl" > "$td/graders.json"
  # A run that did not exit cleanly fails, whatever its graders say.
  jq -s '.[0] + .[1] | .passed = (.passed and .exit == 0)' "$td/run.json" "$td/graders.json" > "$td/grade.json"
  rm -f "$td/graders.json"
  rm -rf "$ws/.agents"
  # Git repositories the agent made (eval-push commits the projects as plain
  # files, as eval-collect leaves them), installed dependencies and caches:
  # CI installs its own, and a project that does not ignore them would push
  # hundreds of megabytes.
  find "$ws" -type d \( -name .git -o -name .venv -o -name node_modules -o -name __pycache__ \
    -o -name .mypy_cache -o -name .ruff_cache -o -name .pytest_cache \) -prune -exec rm -rf {} +
  jq -r '"\(.case)-\(.run): \(if .passed then "pass" else "FAIL" end) (\([.graders[] | select(.passed)] | length)/\(.graders | length)) \(.seconds)s"' "$td/grade.json"
  exit 0
fi

[ $# -eq 2 ] || die "usage: muse-eval.sh SKILL_DIR OUT_DIR"
skill_dir=$(cd "$1" && pwd)
out=$2
name=$(basename "$skill_dir")
[ -f "$skill_dir/SKILL.md" ] || die "no skill at $1"
[ -d "$root/evals/$name" ] || die "no cases at evals/$name"
command -v muse > /dev/null || die "muse is not installed"
[ ! -e "$out/runs" ] || die "$out/runs already exists"
mkdir -p "$out/runs" "$out/traces"
out=$(cd "$out" && pwd)

list=$out/list
: > "$list"
for c in "$root/evals/$name"/*/; do
  c=$(basename "$c")
  # shellcheck disable=SC2254
  case "$c" in ${EVAL_CASE:-*}) ;; *) continue ;; esac
  [ -f "$root/evals/$name/$c/case.yaml" ] || [ -f "$root/evals/$name/$c/prompt.md" ] || continue
  # A case with an opt-in file runs only when asked for: by its exact name in
  # EVAL_CASE, or with EVAL_OPT_IN=1.
  if [ -f "$root/evals/$name/$c/opt-in" ] && [ "${EVAL_CASE:-*}" != "$c" ] && [ "${EVAL_OPT_IN:-0}" != 1 ]; then
    echo "muse-eval: skipping opt-in case $c (EVAL_CASE=$c or EVAL_OPT_IN=1 runs it)" >&2
    continue
  fi
  i=1
  while [ "$i" -le "${EVAL_RUNS:-1}" ]; do
    echo "$c $i" >> "$list"
    i=$((i + 1))
  done
done
[ -s "$list" ] || die "no cases match '${EVAL_CASE:-*}'"
echo "muse-eval: $(wc -l < "$list" | tr -d ' ') runs of $name with ${MUSE_MODEL:-muse-wonder-1.0} at ${MUSE_EFFORT:-medium} effort"

xargs -P "${EVAL_JOBS:-4}" -n 2 sh "$here/muse-eval.sh" --one "$skill_dir" "$out" < "$list"
rm -f "$list"

jq -s '[.[] | {id: "\(.case)-\(.run)", path: "runs/\(.case)/\(.run)"}]' "$out"/traces/*/grade.json > "$out/runs/manifest.json"
jq -s '{model: $m, effort: $e, runs: [.[] | del(.final_message)]}' \
  --arg m "${MUSE_MODEL:-muse-wonder-1.0}" --arg e "${MUSE_EFFORT:-medium}" \
  "$out"/traces/*/grade.json > "$out/result.json"
failed=$(jq '[.runs[] | select(.passed | not)] | length' "$out/result.json")
echo "muse-eval: $(jq '.runs | length' "$out/result.json") runs, $failed failed; result in $out/result.json"
[ "$failed" -eq 0 ]
