#!/bin/sh
# Runs a skill's eval cases with one coding agent and grades what each run
# left behind with scripts/eval-grade.py: the same cases, the same checks and
# the same layout for every agent. It is the one runner.
#
#   sh scripts/eval-agent.sh AGENT SKILL_DIR OUT_DIR
#
# AGENT is an adapter in scripts/agents/ (claude, codex, copilot, dsh, agy,
# muse). Each adapter defines its project skills folder and how to launch the
# agent headless in the workspace (model and effort from its own env vars, for
# example CODEX_MODEL and CODEX_EFFORT), and may give the agent's final
# message. What is shared lives here:
#
# - Case selection. Every case of the skill (a folder in evals/<skill>/ with a
#   case.yaml) runs, or the ones the EVAL_CASE shell glob names.
#   EVAL_RUNS repeats each case (1), EVAL_JOBS runs that many at once (4).
# - Workspaces. For case C, run i, the agent works in OUT_DIR/runs/C/i, a git
#   repository of its own with the scaffold committed, set up by the case's scaffold: these agents
#   run with their sandbox's own network mode, which reaches package
#   registries. The skill is copied into the adapter's skills folder there, and
#   removed again before grading. The trace, prompt, final message, timing,
#   stderr and grade are in OUT_DIR/traces/C-i/.
# - Grading. eval-grade.py checks the workspace against the case's graders
#   folder. No agent's log is read and no model judges anything. A run passes
#   when the agent exited cleanly, every check passed, the adoption check
#   passed if the case has one, and the probe passed if it was asked for.
# - Adoption cases. A case with an adoption.expect file also gets the
#   outside-services recorder (scripts/eval-recorder.sh) first on the agent's
#   PATH, and scripts/adoption-check.sh against the starting commit once the
#   agent has finished. Its result is "adoption" in the grade.
# - The probe. EVAL_PROBE=1 runs scripts/handoff-probe.sh on a plain-prompt
#   workspace after `npm ci`. It runs the project's own check command, which
#   is code the agent wrote, so it is off by default. Each step is cut off at
#   the case's time limit (EVAL_PROBE_TIMEOUT overrides). Its result is "probe".
# - Output. One line a run, naming the checks that failed; with EVAL_RUNS above
#   1, a count per check after the runs. OUT_DIR/result.json holds every run's
#   grade and those counts, with the agent CLI's version and the skill commit.
#
# Exits 1 if any run fails.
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
# on stdout. It may also define agent_final TRACE_FILE, which prints the
# agent's final message from that trace; an adapter whose agent can write the
# message itself puts it in TRACE_DIR/final.txt during agent_run.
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
  prompt=$(sed -n 's/^  prompt: "\(.*\)"$/\1/p' "$cdir/case.yaml")
  tmo=$(sed -n 's/^  timeout_seconds: *//p' "$cdir/case.yaml")
  scaffold=$(sed -n 's/^  scaffold_script: *//p' "$cdir/case.yaml")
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
  expect=$cdir/adoption.expect
  inv=
  if [ -f "$expect" ] && grep -Eq '^[[:space:]]*read-only[[:space:]]*$' "$expect"; then
    inv=$td/inventory.before
    sh "$here/adoption-check.sh" --write-inventory "$ws" > "$inv"
  fi
  mkdir -p "$ws/$AGENT_SKILLS"
  cp -R "$skill_dir" "$ws/$AGENT_SKILLS/"
  # An adoption case (one with an adoption.expect file): keep the starting
  # commit for scripts/adoption-check.sh, and put the outside-services
  # recorder first on the agent's PATH. Its log sits in .git, which the
  # agent's sandbox can write and its diff does not show.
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
  # The final message, for the checks that read it and for the reader. An
  # adapter with neither agent_final nor its own final.txt leaves none, and a
  # check on the final message then fails.
  if [ ! -f "$td/final.txt" ] && command -v agent_final > /dev/null 2>&1; then
    agent_final "$td/trace.jsonl" > "$td/final.txt" || : > "$td/final.txt"
  fi
  # The installed skill is not the agent's work: remove it, and the skills
  # folder if that leaves it empty, before the workspace is graded or pushed.
  rm -rf "${ws:?}/$AGENT_SKILLS/$name"
  # Files the agent itself leaves behind that are not the run's work, named by
  # the adapter's AGENT_LEAVES (paths relative to the workspace).
  for p in ${AGENT_LEAVES:-}; do rm -rf "${ws:?}/$p"; done
  (cd "$ws" && rmdir -p "$AGENT_SKILLS" 2> /dev/null || true)
  if [ -f "$td/final.txt" ]; then set -- "$td/final.txt"; else set --; fi
  python3 -I "$here/eval-grade.py" "$cdir/graders" "$ws" "$@" > "$td/graders.json"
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
    if [ -n "$inv" ]; then
      sh "$here/adoption-check.sh" --json --expect "$expect" --outside-log "$td/outside.log" \
        --inventory "$inv" "$ws" "$(cat "$td/base.sha")" > "$td/adoption.json" 2> "$td/adoption.err" || astatus=$?
    else
      sh "$here/adoption-check.sh" --json --expect "$expect" --outside-log "$td/outside.log" \
        "$ws" "$(cat "$td/base.sha")" > "$td/adoption.json" 2> "$td/adoption.err" || astatus=$?
    fi
    if [ "$astatus" -gt 1 ] || ! jq -e .checks "$td/adoption.json" > /dev/null 2>&1; then
      jq -n --arg d "the check did not run: $(tr '\n' ' ' < "$td/adoption.err")" \
        '{passed: false, checks: [{id: "adoption-check", status: "FAIL", detail: $d}]}' > "$td/adoption.json"
    fi
  fi
  # EVAL_PROBE=1: scripts/handoff-probe.sh on a plain-prompt workspace, with
  # its dependencies installed. It runs the project's own check command, which
  # is code the agent wrote, so it is off unless asked for. Only plain-prompt:
  # an adopted project picks its own gate command. A step that cannot finish
  # is a failed probe, and the other runs go on. Each step gets the case's
  # time limit (EVAL_PROBE_TIMEOUT seconds overrides it), so a check command
  # that hangs is cut off.
  echo null > "$td/probe.json"
  probe_note=
  if [ "${EVAL_PROBE:-}" = 1 ]; then
    if [ "$case" != plain-prompt ]; then
      probe_note=skipped
    elif [ "$status" -eq 0 ]; then
      pstatus=0
      ptmo=${EVAL_PROBE_TIMEOUT:-$tmo}
      if (cd "$ws" && timeout "$ptmo" npm ci) > "$td/probe.txt" 2>&1; then
        timeout "$ptmo" sh "$here/handoff-probe.sh" "$ws" "npm run check" >> "$td/probe.txt" 2>&1 || pstatus=$?
        case "$pstatus" in
          0 | 1) pdetail=$(grep '^handoff-probe: ' "$td/probe.txt" | tail -1) ;;
          *) pdetail="the probe could not run" ;;
        esac
      else
        pstatus=3
        pdetail="npm ci failed"
      fi
      jq -n --arg d "$pdetail" --argjson s "$pstatus" '{passed: ($s == 0), detail: $d}' > "$td/probe.json"
    fi
  fi
  jq -s '.[0] + .[1] + {adoption: .[2], probe: .[3]}
         | .passed = (.passed and .exit == 0 and (.adoption == null or .adoption.passed)
                      and (.probe == null or .probe.passed))' \
    "$td/run.json" "$td/graders.json" "$td/adoption.json" "$td/probe.json" > "$td/grade.json"
  rm -f "$td/graders.json" "$td/adoption.json" "$td/probe.json"
  # Git repositories the agent made, installed dependencies and caches: a
  # saved result would otherwise hold hundreds of megabytes.
  find "$ws" -type d \( -name .git -o -name .venv -o -name node_modules -o -name __pycache__ \
    -o -name .mypy_cache -o -name .ruff_cache -o -name .pytest_cache \) -prune -exec rm -rf {} +
  # One line a run: what passed, then by name what did not.
  jq -r '([.graders[] | select(.passed | not) | .name]) as $missing
    | "\(.case)-\(.run): \(if .passed then "pass" else "FAIL" end)  \([.graders[] | select(.passed)] | length)/\(.graders | length)"
      + (if ($missing | length) > 0 then "  missing: " + ($missing | join(", ")) else "" end)
      + (if .adoption == null then ""
         elif .adoption.passed then "  adoption pass"
         else "  adoption FAIL: " + ([.adoption.checks[] | select(.status == "FAIL") | .id] | join(", ")) end)
      + (if .probe != null then "  probe \(if .probe.passed then "pass" else "FAIL: " + .probe.detail end)"
         elif $note != "" then "  probe \($note)" else "" end)
      + "  \(.seconds)s"' --arg note "$probe_note" "$td/grade.json"
  exit 0
fi

[ $# -eq 3 ] || die "usage: eval-agent.sh AGENT SKILL_DIR OUT_DIR"
skill_dir=$(cd "$2" && pwd)
out=$3
name=$(basename "$skill_dir")
[ -f "$skill_dir/SKILL.md" ] || die "no skill at $2"
[ -d "$root/evals/$name" ] || die "no cases at evals/$name"
command -v "$AGENT_BIN" > /dev/null || die "$AGENT_BIN is not installed (adapter $agent)"
# Every case of the skill (a folder with a case.yaml), or the ones the
# EVAL_CASE glob names.
cases=
for d in "$root/evals/$name"/*/; do
  c=$(basename "$d")
  [ -f "$d/case.yaml" ] || continue
  # shellcheck disable=SC2254
  case "$c" in ${EVAL_CASE:-*}) cases="$cases $c" ;; esac
done
[ -n "$cases" ] || die "no cases match '${EVAL_CASE:-*}'"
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
echo "eval-agent: $(wc -l < "$list" | tr -d ' ') runs of $name with $agent, ${AGENT_MODEL:-default model} at ${AGENT_EFFORT:-default} effort"

# The agent CLI's version and the skill's commit go into result.json only,
# to trace later whether a change came from the model, the CLI or the skill.
# They are taken before the runs start and are not printed. A version
# command that fails, prints nothing or takes longer than
# EVAL_VERSION_TIMEOUT seconds (default 10) leaves the field empty.
# "+dirty" marks uncommitted edits in the skill folder.
cli=
"$AGENT_BIN" --version < /dev/null > "$out/cli-version" 2> /dev/null &
pid=$!
waited=0
while kill -0 "$pid" 2> /dev/null && [ "$waited" -lt "${EVAL_VERSION_TIMEOUT:-10}" ]; do
  sleep 1
  waited=$((waited + 1))
done
if kill -0 "$pid" 2> /dev/null; then
  kill "$pid" 2> /dev/null || true
  wait "$pid" 2> /dev/null || true
elif wait "$pid"; then
  cli=$(head -n 1 "$out/cli-version")
fi
rm -f "$out/cli-version"
skill_commit=$(git -C "$skill_dir" rev-parse --short HEAD 2> /dev/null) || skill_commit=
if [ -n "$skill_commit" ] && [ -n "$(git -C "$skill_dir" status --porcelain -- . 2> /dev/null)" ]; then
  skill_commit="$skill_commit+dirty"
fi

xargs -P "${EVAL_JOBS:-4}" -n 2 sh "$here/eval-agent.sh" --one "$agent" "$skill_dir" "$out" < "$list"
rm -f "$list"

# "checks" counts, for each case and check, the runs that passed it.
jq -s '{agent: $a, model: $m, effort: $e, cli: $cli, skill_commit: $sc, runs: .,
        checks: ([.[] | .case as $c | .graders[] | {case: $c, check: .name, passed}]
                 | group_by([.case, .check])
                 | map({case: .[0].case, check: .[0].check, passed: ([.[] | select(.passed)] | length), runs: length}))}' \
  --arg a "$agent" --arg m "${AGENT_MODEL:-}" --arg e "${AGENT_EFFORT:-}" \
  --arg cli "$cli" --arg sc "$skill_commit" \
  "$out"/traces/*/grade.json > "$out/result.json"
if [ "${EVAL_RUNS:-1}" -gt 1 ]; then
  echo "eval-agent: per check"
  jq -r '.checks[] | "  \(.case) \(.check) \(.passed)/\(.runs)"' "$out/result.json"
fi
failed=$(jq '[.runs[] | select(.passed | not)] | length' "$out/result.json")
echo "eval-agent: $(jq '.runs | length' "$out/result.json") runs, $failed failed; result in $out/result.json"
[ "$failed" -eq 0 ]
