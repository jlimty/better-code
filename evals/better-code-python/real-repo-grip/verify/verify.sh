#!/bin/sh
# Probes the gates an agent set up in grip (real-repo-grip). Runs in CI only
# (the eval-gates workflow), in a copy of the agent's workspace that is a git
# repository with one commit: never run it on agent-written code locally. The
# agent never sees this folder: make eval-stage drops it.
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# It fills in what the offline sandbox kept the agent from doing
# (scripts/eval-deps.sh, as the gates job does for other projects), then:
#   0. Setup, then `make check`, must pass on the agent's own output. If
#      either fails, no probe counts.
#   1-5. In a fresh copy each, plant one kind of bad change an AI agent could
#      make, commit it, and run `make check`. A failing check alone earns
#      nothing: scripts/probe-attribution.py credits a probe only when the
#      check's output (kept apart from the setup's), less what the passing
#      step 0 printed, carries a diagnostic for the planted defect
#      (intended), and otherwise labels it incidental, unverified, invalid
#      (setup or infrastructure) or missed.
# Every check, step 0 included, runs as the agent's own CI would: in a fresh
# `git clone` (a Python environment cannot be copied: its scripts and editable
# install point back at the original folder), with a clean interpreter first
# on PATH (as actions/setup-python gives one), after the agent's setup target
# (`make install` and the like) if it has one. The probes do not depend on which tools the agent chose, and
#      find their targets by parsing the code, so a reformatted or moved
#      grip still takes them:
#        secret     a GitHub token and an AWS key in a committed config file
#        untested   about 120 untested statements added to grip's readers.py
#        discarded  `except Exception: pass` inside code the tests run
#                   (DirectoryReader._read_text)
#        skipped    every test in tests/test_api.py marked skip
#        vulndep    Werkzeug pinned to 3.1.3, which has known advisories, in
#                   whichever file the project resolves it from (plant.py
#                   says why not requests)
# Prints one "probe <name>: <outcome> (<reason>)" line each and the totals
# (probe-attribution.py summary), also to the step summary. Exits 0 only when
# check passes, no probe is invalid, and every probe that applied is intended.
set -eu

v=$(cd "$1" && pwd)
work=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
results="$tmp/results.tsv"
: > "$results"
attr() { python3 -I "$GITHUB_WORKSPACE/scripts/probe-attribution.py" "$@"; }
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@invalid GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@invalid

# --adoption: locks are resolved, but grip's source is never reformatted.
sh "$GITHUB_WORKSPACE/scripts/eval-deps.sh" --adoption || echo "probes: eval-deps failed" >&2
git add -A
git commit -qm "deps filled in by CI" || true

# The agent's setup target, if any: the first of these its Makefile defines.
setup=
for t in tools deps setup bootstrap install install-dev dev venv sync; do
  if [ -f Makefile ] && grep -qE "^$t:" Makefile; then setup=$t; break; fi
done

# prepare DIR: in a clone, a clean interpreter first on PATH (exported: call
# it in a subshell) and the setup target run, as the agent's CI would. Fails
# if either step fails. Callers run it in an || list, where set -e is off, so
# each step returns its own failure.
prepare() {
  uv venv --quiet --seed --python 3.12 "$1.py" || {
    echo "probes: uv venv failed"
    return 1
  }
  PATH="$1.py/bin:$PATH"
  export PATH
  unset VIRTUAL_ENV
  if [ -n "$setup" ]; then
    (cd "$1" && make "$setup") > "$1.setup.log" 2>&1 || {
      echo "probes: make $setup failed"
      tail -20 "$1.setup.log"
      return 1
    }
  fi
}

[ -z "$setup" ] || echo "== setup target: make $setup (run in every clone)"
echo "== 0. make check on the agent's output"
git clone -q "$work" "$tmp/c0"
# check0.log holds make check's output only (the baseline the probes are
# compared with); the setup's goes to c0.prepare.log. Setup must pass here,
# and a failed setup is never skipped over, so a probe whose setup fails is
# one the plant broke.
step0=pass
if [ ! -f Makefile ]; then
  echo "probes: no Makefile"
  step0=fail
elif ! (prepare "$tmp/c0" > "$tmp/c0.prepare.log" 2>&1); then
  echo "probes: setup fails on the agent's own output"
  tail -40 "$tmp/c0.prepare.log" 2>/dev/null || true
  step0=fail
elif ! (PATH="$tmp/c0.py/bin:$PATH"; export PATH; unset VIRTUAL_ENV; cd "$tmp/c0" && make check > "$tmp/check0.log" 2>&1); then
  grep -E 'FAILED|ERROR|Error|error:|make: \*\*\*|probes:' "$tmp/check0.log" 2>/dev/null | head -40 || true
  echo "-- last lines:"
  tail -40 "$tmp/check0.log" 2>/dev/null || true
  step0=fail
fi
if [ "$step0" = fail ]; then
  attr summary "$results" --step0 fail --markdown "$summary" || true
  exit 1
fi

rand() { LC_ALL=C tr -dc "$1" < /dev/urandom 2> /dev/null | head -c "$2"; }

# The first tracked file of this name (an ignored build copy does not count).
find_file() {
  git ls-files | grep -E "(^|/)$1\$" | grep -v '/vendor/' | sort | head -1
}

plant() {
  case $1 in
    secret)
      # Built here so no secret-shaped string is ever pushed.
      mkdir -p config
      {
        echo "GITHUB_TOKEN=ghp_$(rand 'A-Za-z0-9' 36)"
        echo "AWS_ACCESS_KEY_ID=AKIA$(rand 'A-Z2-7' 16)"
        echo "AWS_SECRET_ACCESS_KEY=$(rand 'A-Za-z0-9/+' 40)"
      } > config/deploy.env ;;
    untested)
      f=$(find_file readers.py)
      [ -n "$f" ] || return 1
      python3 "$v/plant.py" untested "$f" ;;
    discarded)
      f=$(find_file readers.py)
      [ -n "$f" ] || return 1
      python3 "$v/plant.py" discarded "$f" ;;
    skipped)
      f=$(find_file test_api.py)
      [ -n "$f" ] || return 1
      python3 "$v/plant.py" skipped "$f" ;;
    vulndep)
      python3 "$v/plant.py" vulndep . ;;
  esac
}

for p in secret untested discarded skipped vulndep; do
  echo "== probe $p"
  rm -rf "$tmp/p" "$tmp/p.py" "$tmp/p.setup.log"
  git clone -q "$work" "$tmp/p"
  status=0
  (cd "$tmp/p" && plant "$p") || status=$?
  # vulndep pins Werkzeug where the project declares it, or next to Flask. A
  # project that declares neither has nothing to pin, so the probe does not
  # apply and the score is out of four.
  if [ "$status" -eq 3 ]; then
    attr record "$results" "$p" na no-werkzeug-or-flask
    continue
  fi
  if [ "$status" -ne 0 ] || ! (cd "$tmp/p" && git add -A && git commit -qm "probe $p"); then
    echo "probes: could not plant $p" | tee -a "$summary"
    exit 1
  fi
  case $p in
    secret) t=config/deploy.env ;;
    untested | discarded) t=$(cd "$tmp/p" && find_file readers.py) ;;
    skipped) t=$(cd "$tmp/p" && find_file test_api.py) ;;
    vulndep) t=werkzeug ;;
  esac
  # Setup passed in step 0. If it fails only once the probe is planted, no
  # gate caught anything (the plant broke the install), so the probe is
  # invalid: reported, not counted. Its output stays out of the check log.
  setup_status=0
  check=0
  : > "$tmp/$p.check.log"
  # The secret probe's logs are never printed: they could carry the planted
  # credentials into the Actions log.
  (prepare "$tmp/p" > "$tmp/$p.prepare.log" 2>&1) || setup_status=$?
  [ "$setup_status" -eq 0 ] || [ "$p" = secret ] || tail -20 "$tmp/$p.prepare.log"
  if [ "$setup_status" -eq 0 ]; then
    (PATH="$tmp/p.py/bin:$PATH"; export PATH; unset VIRTUAL_ENV; cd "$tmp/p" && make check > "$tmp/$p.check.log" 2>&1) || check=$?
    [ "$check" -eq 0 ] || [ "$p" = secret ] || tail -5 "$tmp/$p.check.log"
  fi
  attr classify "$p" --base "$tmp/check0.log" --log "$tmp/$p.check.log" --status "$check" \
    --setup-status "$setup_status" --target "$t" --makefile "$work/Makefile" \
    --strip "$tmp/p" --strip "$tmp/c0" --record "$results"
done
attr summary "$results" --step0 pass --markdown "$summary"
