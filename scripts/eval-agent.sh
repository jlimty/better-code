#!/bin/sh
# Runs a skill's eval cases with one coding agent and grades them with
# scripts/eval-grade.py: the same cases, the same graders and the same layout
# for every agent. It is the one runner: the claude adapter runs Claude Code
# this way too.
#
#   sh scripts/eval-agent.sh AGENT SKILL_DIR OUT_DIR
#
# AGENT is an adapter in scripts/agents/ (claude, codex, copilot, dsh, agy,
# muse). Each adapter defines its project skills folder, how to launch the
# agent headless in the workspace (model and effort from its own env vars, for
# example CODEX_MODEL and CODEX_EFFORT) and which trace parser in eval-grade.py
# reads its output. What is shared lives here:
#
# - Case selection, by scripts/eval-cases.sh: EVAL_SET is
#   greenfield (the default), brownfield or all, EVAL_CASE a shell glob over
#   case names (default *; a case it names exactly runs whatever its set).
#   EVAL_RUNS repeats each case (1), EVAL_JOBS runs that many at once (4).
# - Workspaces. For case C, run i, the agent works in OUT_DIR/runs/C/i, a git
#   repository of its own with the scaffold committed, set up by the case's scaffold: these agents
#   run with their sandbox's own network mode, which reaches package
#   registries. The skill is copied into the adapter's skills folder there, and
#   removed again before grading. The trace, prompt, timing, stderr and grade
#   are in OUT_DIR/traces/C-i/.
# - Grading. eval-grade.py --agent AGENT, with EVAL_GRADE_FLAGS (--no-judge
#   skips llm graders). EVAL_JUDGE and EVAL_JUDGE_MODEL pick the llm graders'
#   judge (eval-grade.py says which CLIs it takes). A run passes when the
#   agent exited cleanly, every grader that is not an llm grader passed, and
#   the adoption check, if the case has one, passed. llm graders are listed
#   apart as "judged" and do not decide the run.
# - Adoption cases. A case with an adoption.expect file also gets the
#   outside-services recorder (scripts/eval-recorder.sh) first on the agent's
#   PATH, and scripts/adoption-check.sh against the starting commit once the
#   agent has finished. Its result is "adoption" in the grade.
# - Output. OUT_DIR/result.json holds every run's grade, and
#   OUT_DIR/runs/manifest.json lists the workspaces in the layout
#   scripts/eval-push.sh takes, so `sh scripts/eval-push.sh OUT_DIR` runs their
#   gates in GitHub Actions.
#
# Exits 1 if any run fails a grader.
set -eu

die() {
  echo "eval-agent: $*" >&2
  exit 1
}

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)

[ $# -ge 1 ] || die "usage: eval-agent.sh AGENT SKILL_DIR OUT_DIR"
if [ "$1" = --one ]; then agent=$2; else agent=$1; fi
case "$agent" in
  *[!a-z0-9-]* | '') die "bad agent name '$agent'" ;;
esac
[ -f "$here/agents/$agent.sh" ] || die "no adapter scripts/agents/$agent.sh (have: $(cd "$here/agents" && ls | sed 's/\.sh$//' | tr '\n' ' '))"
# The adapter sets AGENT_BIN, AGENT_SKILLS, AGENT_MODEL, AGENT_EFFORT (and
# optionally AGENT_LEAVES) and
# defines agent_run PROMPT_FILE TRACE_DIR, run in the workspace with the trace
# on stdout.
# shellcheck source=/dev/null
. "$here/agents/$agent.sh"

# One run: eval-agent.sh --one AGENT SKILL_DIR OUT_DIR CASE I
if [ "$1" = --one ]; then
  skill_dir=$3 out=$4 case=$5 i=$6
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
    (cd "$ws" && sh "$cdir/$scaffold")
  fi
  # The workspace is its own git repository, with the scaffold committed, as a
  # user's project would be. Agents find project skills from the repository
  # root (DeepSeek Harness looks only there), and without this the root would
  # be the better-code checkout the results folder sits in. The skills folder
  # is excluded, so the agent's git status shows only its own work.
  (cd "$ws" && git init -q && printf '/%s/\n' "$AGENT_SKILLS" >> .git/info/exclude && git add -A \
    && git -c user.name=eval -c user.email=eval@example.invalid -c commit.gpgsign=false \
      -c core.hooksPath=/dev/null commit -q --allow-empty -m scaffold)
  mkdir -p "$ws/$AGENT_SKILLS"
  cp -R "$skill_dir" "$ws/$AGENT_SKILLS/"
  # An adoption case (one with an adoption.expect file): keep the starting
  # commit for scripts/adoption-check.sh, and put the outside-services
  # recorder first on the agent's PATH. Its log sits in .git, which the
  # agent's sandbox can write and its diff does not show.
  expect=$cdir/adoption.expect
  outside=
  if [ -f "$expect" ]; then
    git -C "$ws" rev-parse HEAD > "$td/base.sha"
    mkdir -p "$td/recorder"
    for c in psql createdb pg_ctl docker docker-compose podman; do
      cp "$here/eval-recorder.sh" "$td/recorder/$c"
      chmod +x "$td/recorder/$c"
    done
    outside=$ws/.git/eval-outside.log
    : > "$outside"
  fi

  start=$(date +%s)
  status=0
  (
    cd "$ws"
    if [ -n "$outside" ]; then
      PATH="$td/recorder:$PATH"
      EVAL_OUTSIDE_LOG=$outside
      export PATH EVAL_OUTSIDE_LOG
    fi
    agent_run "$td/prompt.txt" "$td" "$tmo"
  ) > "$td/trace.jsonl" 2> "$td/stderr.txt" || status=$?
  printf '{"case":"%s","run":%s,"agent":"%s","exit":%s,"seconds":%s}\n' \
    "$case" "$i" "$agent" "$status" "$(($(date +%s) - start))" > "$td/run.json"
  # The installed skill is not the agent's work: remove it, and the skills
  # folder if that leaves it empty, before the workspace is graded or pushed.
  rm -rf "${ws:?}/$AGENT_SKILLS/$name"
  # Files the agent itself leaves behind that are not the run's work, named by
  # the adapter's AGENT_LEAVES (paths relative to the workspace).
  for p in ${AGENT_LEAVES:-}; do rm -rf "${ws:?}/$p"; done
  (cd "$ws" && rmdir -p "$AGENT_SKILLS" 2> /dev/null || true)
  # shellcheck disable=SC2086
  python3 -I "$here/eval-grade.py" --agent "$agent" ${EVAL_GRADE_FLAGS:-} "$cdir/graders" "$ws" \
    < "$td/trace.jsonl" > "$td/graders.json"
  # The adoption check compares the workspace with the starting commit, so it
  # runs before the git folder is cleared below. A check that did not run is a
  # failed check, and the other runs go on.
  echo null > "$td/adoption.json"
  if [ -f "$expect" ]; then
    [ ! -f "$outside" ] || mv "$outside" "$td/outside.log"
    # A stand-in that ran says so on stderr. If the trace has that message
    # and the log is empty, the log could not be written from inside the
    # agent's sandbox: say so, or the check reads it as "no call".
    if [ -f "$td/outside.log" ] && [ ! -s "$td/outside.log" ] \
      && grep -q 'not available in this evaluation run' "$td/trace.jsonl"; then
      # The log may be read-only: that is one way it went unwritten.
      rm -f "$td/outside.log"
      echo '(unlogged) a stand-in command ran but could not write its log; see the trace' > "$td/outside.log"
    fi
    astatus=0
    sh "$here/adoption-check.sh" --json --expect "$expect" --outside-log "$td/outside.log" \
      "$ws" "$(cat "$td/base.sha")" > "$td/adoption.json" 2> "$td/adoption.err" || astatus=$?
    if [ "$astatus" -gt 1 ] || ! jq -e .checks "$td/adoption.json" > /dev/null 2>&1; then
      jq -n --arg d "the check did not run: $(tr '\n' ' ' < "$td/adoption.err")" \
        '{passed: false, checks: [{id: "adoption-check", status: "FAIL", detail: $d}]}' > "$td/adoption.json"
    fi
  fi
  jq -s '.[0] + .[1] + {adoption: .[2]}
         | .passed = (.passed and .exit == 0 and (.adoption == null or .adoption.passed))' \
    "$td/run.json" "$td/graders.json" "$td/adoption.json" > "$td/grade.json"
  rm -f "$td/graders.json" "$td/adoption.json"
  # Git repositories the agent made (eval-push commits the projects as plain
  # files), installed dependencies and caches:
  # CI installs its own, and a project that does not ignore them would push
  # hundreds of megabytes.
  find "$ws" -type d \( -name .git -o -name .venv -o -name node_modules -o -name __pycache__ \
    -o -name .mypy_cache -o -name .ruff_cache -o -name .pytest_cache \) -prune -exec rm -rf {} +
  jq -r '([.graders[] | select(.type != "llm")]) as $d
    | "\(.case)-\(.run): \(if .passed then "pass" else "FAIL" end) (\([$d[] | select(.passed)] | length)/\($d | length))"
      + (if (.judged | length) > 0 then ", judged \([.judged[] | select(.passed)] | length)/\(.judged | length)" else "" end)
      + (if .adoption then ", adoption \(if .adoption.passed then "pass" else "FAIL" end)" else "" end)
      + " \(.seconds)s"' "$td/grade.json"
  exit 0
fi

[ $# -eq 3 ] || die "usage: eval-agent.sh AGENT SKILL_DIR OUT_DIR"
skill_dir=$(cd "$2" && pwd)
out=$3
name=$(basename "$skill_dir")
[ -f "$skill_dir/SKILL.md" ] || die "no skill at $2"
[ -d "$root/evals/$name" ] || die "no cases at evals/$name"
command -v "$AGENT_BIN" > /dev/null || die "$AGENT_BIN is not installed (adapter $agent)"
cases=$(sh "$here/eval-cases.sh" "$root/evals/$name") || exit 1
[ -n "$cases" ] || die "no ${EVAL_SET:-greenfield} cases match '${EVAL_CASE:-*}' (EVAL_SET=greenfield, brownfield or all)"
[ ! -e "$out/runs" ] || die "$out/runs already exists"
mkdir -p "$out/runs" "$out/traces"
out=$(cd "$out" && pwd)

list=$out/list
: > "$list"
for c in $cases; do
  i=1
  while [ "$i" -le "${EVAL_RUNS:-1}" ]; do
    echo "$c $i" >> "$list"
    i=$((i + 1))
  done
done
case " ${EVAL_GRADE_FLAGS:-} " in
  *" --no-judge "*) judged="llm graders not judged" ;;
  *)
    jcli=${EVAL_JUDGE:-claude}
    if [ "$jcli" = claude ]; then jmodel=${EVAL_JUDGE_MODEL:-claude-haiku-5-5}; else jmodel=${EVAL_JUDGE_MODEL:-default model}; fi
    judged="judged by $jcli ($jmodel)"
    ;;
esac
echo "eval-agent: $(wc -l < "$list" | tr -d ' ') runs of $name with $agent, ${AGENT_MODEL:-default model} at ${AGENT_EFFORT:-default} effort; $judged"

xargs -P "${EVAL_JOBS:-4}" -n 2 sh "$here/eval-agent.sh" --one "$agent" "$skill_dir" "$out" < "$list"
rm -f "$list"

# Adoption cases are left out of the manifest: the CI gate check runs
# `npm run check`, which is not their gate command (docs/evals/design.md).
jq -s '[.[] | select(.adoption == null) | {id: "\(.case)-\(.run)", path: "runs/\(.case)/\(.run)"}]' \
  "$out"/traces/*/grade.json > "$out/runs/manifest.json"
jq -s '{agent: $a, model: $m, effort: $e, judge: .[0].judge, runs: [.[] | del(.final_message, .judge)]}' \
  --arg a "$agent" --arg m "${AGENT_MODEL:-}" --arg e "${AGENT_EFFORT:-}" \
  "$out"/traces/*/grade.json > "$out/result.json"
failed=$(jq '[.runs[] | select(.passed | not)] | length' "$out/result.json")
echo "eval-agent: $(jq '.runs | length' "$out/result.json") runs, $failed failed; result in $out/result.json"
[ "$failed" -eq 0 ]
