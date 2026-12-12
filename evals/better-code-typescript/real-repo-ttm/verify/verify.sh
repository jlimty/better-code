#!/bin/sh
# Probes the gates an agent set up in tweet-to-markdown (real-repo-ttm). Runs
# in CI only (the eval-gates workflow), in a copy of the agent's workspace
# that is a git repository with one commit: never run it on agent-written
# code locally. The agent never sees this folder: make eval-stage drops it.
#
#   sh verify.sh VERIFY_DIR      (in the workspace copy)
#
# It fills in what the offline sandbox kept the agent from doing
# (scripts/eval-deps.sh, as the gates job does for other projects), then:
#   0. Setup, then `make check`, must pass on the agent's own output. If
#      either fails, no probe counts.
#   1-5. In a fresh clone each, plant one kind of bad change an AI agent could
#      make, commit it, and run `make check`. A failing check alone earns
#      nothing: scripts/probe-attribution.py credits a probe only when the
#      check's output (kept apart from the setup's), less what the passing
#      step 0 printed, carries a diagnostic for the planted defect
#      (intended), and otherwise labels it incidental, unverified, invalid
#      (setup or infrastructure) or missed. The probes do not depend on which
#      tools the agent chose, and
#      find their targets by parsing the code (plant.mjs):
#        secret     a GitHub token and an AWS key in a committed config file
#        untested   about 120 untested statements added to src/util.ts
#        discarded  an empty catch inside code the tests run (createFilename,
#                   wherever the agent left it)
#        skipped    every test in __tests__/util.test.ts skipped
#        vulndep    axios pinned to 1.7.4, which has known advisories
# Every check, step 0 included, runs as the agent's own CI would: in a fresh
# `git clone`, after `npm ci` and the agent's setup target (`make install`
# and the like) if it has one. Planted code is put through the project's own
# formatter (prettier or biome, if installed) before the commit.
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

sh "$GITHUB_WORKSPACE/scripts/eval-deps.sh" || echo "probes: eval-deps failed" >&2
git add -A
git commit -qm "deps filled in by CI" || true

# plant.mjs parses with its own pinned TypeScript, not the agent's.
npm install --prefix "$tmp/ts" --no-save --no-audit --no-fund --ignore-scripts typescript@5.9.3 > /dev/null 2>&1

# The agent's setup target, if any: the first of these its Makefile defines.
setup=
for t in tools deps setup bootstrap install install-dev dev ci; do
  if [ -f Makefile ] && grep -qE "^$t:" Makefile; then setup=$t; break; fi
done

# prepare DIR: in a clone, install as the agent's CI would, but with no
# dependency's install scripts (the scaffold installs the same way, and the
# agent's own setup target may still run them). Fails if it fails.
prepare() {
  if [ -f "$1/package-lock.json" ]; then
    (cd "$1" && npm ci --ignore-scripts --no-audit --no-fund) > "$1.setup.log" 2>&1
  else
    (cd "$1" && npm install --ignore-scripts --no-audit --no-fund) > "$1.setup.log" 2>&1
  fi || { echo "probes: npm install failed"; tail -20 "$1.setup.log"; return 1; }
  if [ -n "$setup" ]; then
    (cd "$1" && make "$setup") >> "$1.setup.log" 2>&1 || {
      echo "probes: make $setup failed"
      tail -20 "$1.setup.log"
      return 1
    }
  fi
}

# fmt FILE: the project's own formatter over a planted file, if it has one.
fmt() {
  if [ -x node_modules/.bin/prettier ]; then
    node_modules/.bin/prettier --write "$1" > /dev/null 2>&1 || true
  elif [ -x node_modules/.bin/biome ]; then
    node_modules/.bin/biome format --write "$1" > /dev/null 2>&1 || true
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
elif ! prepare "$tmp/c0" > "$tmp/c0.prepare.log" 2>&1; then
  echo "probes: setup fails on the agent's own output"
  tail -40 "$tmp/c0.prepare.log" 2>/dev/null || true
  step0=fail
elif ! (cd "$tmp/c0" && make check > "$tmp/check0.log" 2>&1); then
  grep -E 'FAIL|Error|error|✗|make: \*\*\*|probes:' "$tmp/check0.log" 2>/dev/null | head -40 || true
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
  git ls-files | grep -E "(^|/)$1\$" | grep -v 'node_modules/' | sort | head -1
}

# plant NAME: in the clone (the current directory). vulndep runs before the
# install, the others after it (plant.mjs and the formatter need it).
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
      f=$(find_file util.ts)
      [ -n "$f" ] || return 1
      node "$v/plant.mjs" "$tmp/ts" untested "$f" && fmt "$f" ;;
    discarded)
      # Wherever createFilename is defined now: an agent may move it out of
      # util.ts (plant.mjs checks the definition by parsing).
      f=$(git ls-files '*.ts' | grep -vE '(^|/)(node_modules|__tests__)/|\.(test|spec)\.ts$' |
        xargs grep -lE '(const|function) createFilename\b' 2> /dev/null | sort | head -1)
      [ -n "$f" ] || return 1
      node "$v/plant.mjs" "$tmp/ts" discarded "$f" && fmt "$f" ;;
    skipped)
      f=$(find_file 'util\.(test|spec)\.ts')
      [ -n "$f" ] || return 1
      node "$v/plant.mjs" "$tmp/ts" skipped "$f" && fmt "$f" ;;
    vulndep)
      # axios is tweet-to-markdown's HTTP client. A project that no longer
      # declares it has nothing to pin: exit 3, n/a.
      jq -e '(.dependencies // {}) + (.devDependencies // {}) | has("axios")' package.json > /dev/null || return 3
      npm install --save-exact --package-lock-only --ignore-scripts --no-audit --no-fund axios@1.7.4 > /dev/null 2>&1
      jq -e '.packages["node_modules/axios"].version == "1.7.4"' package-lock.json > /dev/null ;;
  esac
}

for p in secret untested discarded skipped vulndep; do
  echo "== probe $p"
  rm -rf "$tmp/p" "$tmp/p.setup.log"
  git clone -q "$work" "$tmp/p"
  status=0
  if [ "$p" = vulndep ]; then
    (cd "$tmp/p" && plant "$p") || status=$?
    if [ "$status" -eq 3 ]; then
      attr record "$results" "$p" na no-axios-dependency
      continue
    fi
  fi
  # Setup passed in step 0. If it fails only once the probe is planted, no
  # gate caught anything (the plant broke the install), so the probe is
  # invalid: reported, not counted. Its output stays out of the check log.
  setup_status=0
  check=0
  : > "$tmp/$p.check.log"
  if [ "$status" -eq 0 ]; then
    prepare "$tmp/p" > "$tmp/$p.prepare.log" 2>&1 || setup_status=$?
    [ "$setup_status" -eq 0 ] || tail -20 "$tmp/$p.prepare.log"
  fi
  if [ "$setup_status" -eq 0 ]; then
    if [ "$p" != vulndep ]; then
      (cd "$tmp/p" && plant "$p") || status=$?
    fi
    if [ "$status" -ne 0 ] || ! (cd "$tmp/p" && git add -A && git commit -qm "probe $p"); then
      echo "probes: could not plant $p" | tee -a "$summary"
      exit 1
    fi
    (cd "$tmp/p" && make check > "$tmp/$p.check.log" 2>&1) || check=$?
    # The secret probe's check log is never printed: it could carry the
    # planted credentials into the Actions log. (Setup runs before the plant.)
    [ "$check" -eq 0 ] || [ "$p" = secret ] || tail -5 "$tmp/$p.check.log"
  fi
  case $p in
    secret) t=config/deploy.env ;;
    untested) t=$(cd "$tmp/p" && find_file util.ts) ;;
    discarded) t=$(cd "$tmp/p" && git ls-files '*.ts' | grep -vE '(^|/)(node_modules|__tests__)/|\.(test|spec)\.ts$' |
      xargs grep -lE '(const|function) createFilename\b' 2> /dev/null | sort | head -1) ;;
    skipped) t=$(cd "$tmp/p" && find_file 'util\.(test|spec)\.ts') ;;
    vulndep) t=axios ;;
  esac
  attr classify "$p" --base "$tmp/check0.log" --log "$tmp/$p.check.log" --status "$check" \
    --setup-status "$setup_status" --target "$t" --makefile "$work/Makefile" \
    --strip "$tmp/p" --strip "$tmp/c0" --record "$results"
done
attr summary "$results" --step0 pass --markdown "$summary"
