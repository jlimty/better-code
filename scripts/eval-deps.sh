#!/bin/sh
# Fills in the dependencies an eval sandbox kept an agent from fetching, before
# the CI gate check runs the agent's check command (`make check`, or
# `npm run check` for a TypeScript project).
#
#   sh eval-deps.sh             (run with the project as the working directory)
#   sh eval-deps.sh --adoption  (an existing project a real-repo verify.sh adopts)
#
# The project must be a git repository with one commit of the agent's files,
# so the step can report what it changed. In order:
#   1. runs the project's own bootstrap script, if exactly one file is
#      scripts/*bootstrap*.sh or a scripts/*.sh that runs `go get -tool`;
#      with no such script, runs `make <target>` if exactly one Makefile
#      target's recipe runs `go get -tool` (a `tools` or `deps` target);
#   2. runs `go mod tidy` in the root module and in each tools/*/ module;
#   3. for a Python project (pyproject.toml), runs `uv lock` unless uv.lock
#      exists and `uv lock --check` says it is current (an offline sandbox
#      cannot resolve, so agents there often leave no lock or a stale one),
#      then `ruff format .` when ruff is a dependency (the sandbox cannot
#      install it, so the agent could not format). With --adoption the lock
#      is still resolved but nothing is formatted: in an existing project the
#      source and its formatting are the upstream's, and the agent's lint
#      baseline was measured against them as they are;
#   4. for a TypeScript project (package.json), runs
#      `npm install --package-lock-only --ignore-scripts` unless
#      package-lock.json exists and `npm ls --package-lock-only` accepts it: the sandbox's npm
#      cache holds only the seeded tools, so an agent there may leave no
#      package-lock.json, or one that misses a runtime dependency it could not
#      install. Nothing is installed and no script of the project runs;
#   5. fails if the Makefile names a tools/<x>/go.mod that still does not
#      exist or has no tool directive: CI does not invent tool pins;
#   6. prints changed=true (with a diff stat) or changed=false, and appends
#      the same line to $GITHUB_OUTPUT when it is set.
#
# Runs only on CI runners: the project is agent-written code.
set -eu

die() {
  echo "eval-deps: $*" >&2
  exit 1
}

adoption=false
case $# in
  0) ;;
  1) [ "$1" = --adoption ] || die "usage: eval-deps.sh [--adoption]"; adoption=true ;;
  *) die "usage: eval-deps.sh [--adoption]" ;;
esac

# The skills name no script, so an agent picks its own name (pin-tools.sh,
# setup-tools.sh): a script that runs `go get -tool` is a bootstrap script too.
boots=
n=0
for f in scripts/*.sh; do
  [ -f "$f" ] || continue
  case "$f" in
    *bootstrap*) ;;
    *) grep -q 'go get -tool' "$f" || continue ;;
  esac
  boots="$boots $f"
  n=$((n + 1))
done
[ "$n" -le 1 ] || die "more than one bootstrap script:$boots"
if [ "$n" -eq 1 ]; then
  echo "eval-deps: running${boots}"
  sh $boots
elif [ -f Makefile ]; then
  # Some agents put the bootstrap in the Makefile instead (`make tools`).
  targets=$(awk '
    /^[A-Za-z0-9_.\/-]+[ \t]*:([^=]|$)/ { t = $0; sub(/[ \t]*:.*/, "", t); next }
    /^\t/ && t != "" && /go get -tool/ { print t; t = "" ; next }
    !/^\t/ { t = "" }
  ' Makefile | sort -u)
  nt=$(printf '%s' "$targets" | grep -c . || true)
  [ "$nt" -le 1 ] || die "more than one Makefile target runs go get -tool: $(echo $targets)"
  if [ "$nt" -eq 1 ]; then
    echo "eval-deps: running make $targets"
    make "$targets"
  fi
fi

if [ -f go.mod ]; then
  echo "eval-deps: go mod tidy (root)"
  go mod tidy
fi
for d in tools/*/; do
  [ -f "$d/go.mod" ] || continue
  echo "eval-deps: go mod tidy (${d%/})"
  (cd "$d" && go mod tidy)
done

if [ -f pyproject.toml ]; then
  if [ -f uv.lock ] && uv lock --check > /dev/null 2>&1; then
    echo "eval-deps: uv.lock is current"
  else
    echo "eval-deps: uv lock"
    uv lock
  fi
  # The sandbox cannot install ruff either, so an agent there never formats.
  # Formatting is mechanical: fill it in, and the report says the project
  # needed it (changed=true, with the diff stat). ruff needs only its own
  # wheel, at the version uv.lock pins: nothing of the project is installed
  # or built (a real project may depend on source-only packages), so no setup
  # script of theirs runs here.
  if [ "$adoption" = true ]; then
    echo "eval-deps: adoption: source left as committed (no ruff format)"
  elif grep -q '"ruff' pyproject.toml; then
    rv=$(awk '/^name = "ruff"$/ { f = 1; next } f && /^version = / { gsub(/"/, "", $3); print $3; exit }' uv.lock)
    echo "eval-deps: ruff format . (ruff ${rv:-latest} only, project not installed)"
    uv tool run "ruff${rv:+==$rv}" format .
  fi
fi

if [ -f package.json ]; then
  # Only a missing or stale lock is rewritten: a newer npm reformats a current
  # lock wholesale, which would mark a clean project as filled in.
  if [ -f package-lock.json ] && npm ls --package-lock-only --all > /dev/null 2>&1; then
    echo "eval-deps: package-lock.json is current"
  else
    echo "eval-deps: npm install --package-lock-only --ignore-scripts"
    npm install --package-lock-only --ignore-scripts --no-audit --no-fund
  fi
fi

if [ -f Makefile ]; then
  for m in $(grep -o 'modfile=tools/[^ ]*/go.mod' Makefile | sed 's/^modfile=//' | sort -u); do
    [ -f "$m" ] || die "Makefile names $m, which does not exist and no bootstrap script or target created it"
    grep -qE '^tool[[:space:](]' "$m" || die "Makefile names $m, which pins no tool (no tool directive) and no bootstrap script or target added one"
  done
fi

if [ -n "$(git status --porcelain)" ]; then
  line=changed=true
  echo "$line"
  git add -A
  git diff --cached --stat
  git reset -q
else
  line=changed=false
  echo "$line"
fi
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "$line" >> "$GITHUB_OUTPUT"
fi
