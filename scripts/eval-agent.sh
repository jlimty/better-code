#!/bin/sh
# Runs a skill's eval cases with one coding agent and grades them with
# scripts/eval-grade.py: the same cases, the same graders and the same layout
# for every agent. `make eval` (`claude plugin eval`) stays the main Claude Code
# run; the claude adapter runs Claude Code this way too, for a like-for-like
# comparison with the other agents.
#
#   sh scripts/eval-agent.sh AGENT SKILL_DIR OUT_DIR
#
# AGENT is an adapter in scripts/agents/ (claude, codex, copilot, dsh, agy,
# muse). Each adapter defines its project skills folder, how to launch the
# agent headless in the workspace (model and effort from its own env vars, for
# example CODEX_MODEL and CODEX_EFFORT) and which trace parser in eval-grade.py
# reads its output. What is shared lives here:
#
# - Case selection, by scripts/eval-cases.sh, as for `make eval`: EVAL_SET is
#   greenfield (the default), brownfield or all, EVAL_CASE a shell glob over
#   case names (default *; a case it names exactly runs whatever its set).
#   EVAL_RUNS repeats each case (1), EVAL_JOBS runs that many at once (4).
# - Workspaces. For case C, run i, the agent works in OUT_DIR/runs/C/i, a git
#   repository of its own with the scaffold committed, set up by the case's scaffold without its offline cache-seeding line: these agents
#   run with their sandbox's own network mode, which reaches package
#   registries. The skill is copied into the adapter's skills folder there, and
#   removed again before grading. The trace, prompt, timing, stderr and grade
#   are in OUT_DIR/traces/C-i/.
# - Grading. eval-grade.py --agent AGENT, with EVAL_GRADE_FLAGS (--no-judge
#   skips llm graders). EVAL_JUDGE and EVAL_JUDGE_MODEL pick the llm graders'
#   judge (eval-grade.py says which CLIs it takes). A run that did not exit
#   cleanly fails.
# - Output. OUT_DIR/result.json holds every run's grade, and
#   OUT_DIR/runs/manifest.json lists the workspaces in the layout
#   scripts/eval-push.sh takes, so `sh scripts/eval-push.sh OUT_DIR` runs their
#   gates in GitHub Actions.
#
# - Cleanup. Once a run is graded, or if it is interrupted, the agent's git
#   folders, installed dependencies and tool caches are deleted from its
#   workspace. Each run's PGHOST points at a folder with no server, so a
#   database client's default connection does not reach a PostgreSQL server on
#   this machine. An agent can still name one, so the databases on the local
#   server (libpq's defaults and PG* variables) are listed before the runs, and
#   any that appeared by the end, or on Ctrl-C, are named. The runner cannot
#   tell an agent's database from one you made meanwhile, so it leaves them
#   alone unless EVAL_DROP_DBS=1, which drops every one of them.
# - Instruction files. Some agents read AGENTS.md or CLAUDE.md in folders above
#   the workspace, such as this checkout's own. The runner names any it finds.
#   An adapter says what its agent does with them in AGENT_INSTRUCTIONS:
#   `excluded` (the adapter leaves them out, as claude does with
#   claudeMdExcludes) or `not-read` (the agent does not look above the
#   workspace, as codex). For an adapter that says neither, nobody has checked,
#   and the run refuses to start while such a file exists;
#   EVAL_ALLOW_INSTRUCTION_FILES=1 runs anyway.
#
# Exits 1 if any run fails a grader.
set -eu

die() {
  echo "eval-agent: $*" >&2
  exit 1
}

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)

# instruction_files DIR: the agent instruction files in DIR's parent and every
# folder above it, one path per line.
instruction_files() {
  p=$(cd "$1" && pwd -P)
  while [ "$p" != / ]; do
    p=$(dirname "$p")
    for f in AGENTS.md CLAUDE.md CLAUDE.local.md .claude/CLAUDE.md GEMINI.md; do
      [ ! -f "${p%/}/$f" ] || echo "${p%/}/$f"
    done
  done
}

[ $# -ge 1 ] || die "usage: eval-agent.sh AGENT SKILL_DIR OUT_DIR"
if [ "$1" = --one ]; then agent=$2; else agent=$1; fi
case "$agent" in
  *[!a-z0-9-]* | '') die "bad agent name '$agent'" ;;
esac
[ -f "$here/agents/$agent.sh" ] || die "no adapter scripts/agents/$agent.sh (have: $(cd "$here/agents" && ls | sed 's/\.sh$//' | tr '\n' ' '))"
# The adapter sets AGENT_BIN, AGENT_SKILLS, AGENT_MODEL, AGENT_EFFORT (and
# optionally AGENT_LEAVES and AGENT_INSTRUCTIONS) and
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
  # Git repositories the agent made (eval-push commits the projects as plain
  # files, as eval-collect leaves them), installed dependencies and caches:
  # CI installs its own, and a project that does not ignore them would push
  # hundreds of megabytes. Runs once the run is graded, and on an interrupt.
  tidy_ws() {
    [ -d "$ws" ] || return 0
    find "$ws" -type d \( -name .git -o -name .venv -o -name node_modules -o -name __pycache__ \
      -o -name .mypy_cache -o -name .ruff_cache -o -name .pytest_cache \) -prune \
      -exec sh -c 'chmod -R u+w "$@" 2> /dev/null; rm -rf "$@"' sh {} + 2> /dev/null || true
  }
  trap tidy_ws EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  # A client's default connection finds no server here (see Cleanup above).
  PGHOST=$td/no-postgres
  export PGHOST
  unset PGHOSTADDR PGSERVICE DATABASE_URL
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

  start=$(date +%s)
  status=0
  (cd "$ws" && agent_run "$td/prompt.txt" "$td" "$tmo") > "$td/trace.jsonl" 2> "$td/stderr.txt" || status=$?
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
  jq -s '.[0] + .[1] | .passed = (.passed and .exit == 0)' "$td/run.json" "$td/graders.json" > "$td/grade.json"
  rm -f "$td/graders.json"
  tidy_ws
  jq -r '"\(.case)-\(.run): \(if .passed then "pass" else "FAIL" end) (\([.graders[] | select(.passed)] | length)/\(.graders | length)) \(.seconds)s"' "$td/grade.json"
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

found=$(instruction_files "$out/runs")
if [ -n "$found" ]; then
  echo "eval-agent: instruction files above the workspaces, which some agents read:" >&2
  printf '%s\n' "$found" | sed 's/^/  /' >&2
  case "${AGENT_INSTRUCTIONS:-}" in
    excluded) echo "eval-agent: the $agent adapter leaves them out" >&2 ;;
    not-read) echo "eval-agent: $agent does not read instruction files above the workspace" >&2 ;;
    *)
      if [ "${EVAL_ALLOW_INSTRUCTION_FILES:-}" = 1 ]; then
        echo "eval-agent: nobody has checked whether $agent reads them; running anyway (EVAL_ALLOW_INSTRUCTION_FILES=1), so do not compare these results with runs made without them" >&2
      else
        rm -rf "$out/runs" "$out/traces" "$list"
        rmdir "$out" 2> /dev/null || true
        die "nobody has checked whether $agent reads those files, and they could change its results. Check it and set AGENT_INSTRUCTIONS in scripts/agents/$agent.sh, or run anyway with EVAL_ALLOW_INSTRUCTION_FILES=1"
      fi
      ;;
  esac
fi

# pg_list FILE: the local server's databases, sorted, into FILE; fails if
# there is no psql or no server.
pg_list() {
  command -v psql > /dev/null || return 1
  PGCONNECT_TIMEOUT=3 psql -X -At -d postgres -c 'select datname from pg_database' > "$1.raw" 2> /dev/null \
    || { rm -f "$1.raw"; return 1; }
  sort "$1.raw" > "$1"
  rm -f "$1.raw"
}
# pg_tidy: names the databases that appeared since pg_list wrote pg-before,
# and drops them when EVAL_DROP_DBS=1.
pg_tidy() {
  [ -f "$out/pg-before" ] || return 0
  if pg_list "$out/pg-after"; then
    comm -13 "$out/pg-before" "$out/pg-after" | while IFS= read -r db; do
      if [ "${EVAL_DROP_DBS:-}" != 1 ]; then
        echo "eval-agent: database $db appeared on the local PostgreSQL server during the runs and was left alone; if the runs made it, drop it (dropdb $db), or set EVAL_DROP_DBS=1 to drop such databases" >&2
      elif dropdb --force "$db" 2> /dev/null || dropdb "$db" 2> /dev/null; then
        echo "eval-agent: dropped database $db, made during the runs"
      else
        echo "eval-agent: could not drop database $db, made during the runs" >&2
      fi
    done
  else
    echo "eval-agent: could not list the local PostgreSQL databases to find any the runs made" >&2
  fi
  rm -f "$out/pg-before" "$out/pg-after"
}
if pg_list "$out/pg-before"; then
  trap pg_tidy EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
fi

xargs -P "${EVAL_JOBS:-4}" -n 2 sh "$here/eval-agent.sh" --one "$agent" "$skill_dir" "$out" < "$list"
rm -f "$list"

# A case with verify/verify.sh (hidden checks, run in CI) gets the folder in
# runs/C/verify and its entries a "verify" field, as in eval-collect.sh.
for c in $cases; do
  if [ -f "$root/evals/$name/$c/verify/verify.sh" ] && [ -d "$out/runs/$c" ]; then
    rm -rf "$out/runs/$c/verify"
    cp -R "$root/evals/$name/$c/verify" "$out/runs/$c/verify"
  fi
done
jq -s '[.[] | {id: "\(.case)-\(.run)", path: "runs/\(.case)/\(.run)"}
  + (.case as $c | if ($verified | any(. == $c)) then {verify: "runs/\($c)/verify"} else {} end)]' \
  --argjson verified "$(for c in $cases; do [ -f "$root/evals/$name/$c/verify/verify.sh" ] && echo "$c"; done | jq -R . | jq -sc .)" \
  "$out"/traces/*/grade.json > "$out/runs/manifest.json"
jq -s '{agent: $a, model: $m, effort: $e, judge: .[0].judge, runs: [.[] | del(.final_message, .judge)]}' \
  --arg a "$agent" --arg m "${AGENT_MODEL:-}" --arg e "${AGENT_EFFORT:-}" \
  "$out"/traces/*/grade.json > "$out/result.json"
failed=$(jq '[.runs[] | select(.passed | not)] | length' "$out/result.json")
echo "eval-agent: $(jq '.runs | length' "$out/result.json") runs, $failed failed; result in $out/result.json"
[ "$failed" -eq 0 ]
