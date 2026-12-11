#!/bin/sh
# Fills the run's uv cache with the tools the skill tells agents to install, so
# an agent in the offline sandbox can still `uv add --dev ruff ...` and run its
# own lint, format, type and test gates. Without this it can install nothing
# and never sees its lint findings until the CI gate check.
#
#   sh seed-uv-cache.sh      (from a case's scaffold, in the run's workspace)
#
# The workspace is <home>/cwd and the agent's uv uses <home>/.cache/uv. This
# runs as the operator with network, before the agent starts. It resolves a
# throwaway project universally (`uv lock`, so the agent's own universal lock
# finds metadata for every marker branch, e.g. colorama on Windows) and syncs
# it (so this platform's wheels are cached), then deletes the project. Nothing
# is left in the workspace. About 300 MB per run, in the kept run directory.
#
# Only packages the skill names are seeded: its dev tools, tzdata, and the
# uv_build backend that `uv init --package` writes. When the workspace already
# holds a project with a uv.lock (a case's fixture), everything that lock pins
# is seeded too, so `uv sync --locked` works. SEED_UV_EXTRA (space-separated
# requirement strings) adds a case's own runtime dependencies, for a real
# project that has no uv.lock. Runtime dependencies an agent picks itself stay
# uninstallable offline.
set -eu

ws=$(pwd)
home=$(cd .. && pwd)
[ "$(basename "$(pwd)")" = cwd ] || {
  echo "seed-uv-cache: expected to run in <home>/cwd, not $(pwd)" >&2
  exit 1
}
uv_version=$(uv --version | awk '{print $2}')
uv_next_minor=$(echo "$uv_version" | awk -F. '{print $1 "." $2 + 1 ".0"}')

extra=
for r in ${SEED_UV_EXTRA:-}; do extra="$extra \"$r\","; done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/pyproject.toml" <<EOF
[project]
name = "seed"
version = "0"
requires-python = ">=3.12"
dependencies = [
  "coverage", "mutmut", "mypy", "pip-audit", "pytest", "pytest-cov", "ruff",
  "tzdata", "uv_build>=$uv_version,<$uv_next_minor",$extra
]
EOF

export UV_CACHE_DIR="$home/.cache/uv"
cd "$tmp"
# A universal lock reads each compiled package's metadata from one wheel that
# uv picks by the project's Python floor (for coverage on >=3.14, an Android
# cp314 wheel). Offline, the agent's lock asks for exactly that file, so lock
# once per floor an agent might write.
for py in 3.14 3.13 3.12; do
  sed -i.bak "s/^requires-python = .*/requires-python = \">=$py\"/" pyproject.toml
  uv lock --quiet
  if uv python find "$py" > /dev/null 2>&1; then
    UV_PROJECT_ENVIRONMENT="$tmp/venv-$py" uv sync --quiet --no-install-project --python "$py"
  fi
done
# A fixture's own lock: wheels only (no sdist builds run as the operator), into
# a throwaway environment, so nothing is written to the workspace.
# Syncing caches wheels but not the index pages; an agent that adds a package
# re-resolves the whole lock, so also re-resolve a copy (pyproject.toml and
# uv.lock only) with --upgrade, which fetches every package's index page.
if [ -f "$ws/uv.lock" ]; then
  cd "$ws"
  UV_PROJECT_ENVIRONMENT="$tmp/venv-ws" uv sync --quiet --locked --no-install-project --no-build
  mkdir "$tmp/ws-lock"
  cp "$ws/pyproject.toml" "$ws/uv.lock" "$tmp/ws-lock/"
  cd "$tmp/ws-lock"
  uv lock --quiet --upgrade
  # Re-resolving can move off a pinned version (a yanked one, say), so cache the
  # upgraded lock's wheels too.
  UV_PROJECT_ENVIRONMENT="$tmp/venv-ws-up" uv sync --quiet --no-install-project --no-build
fi
# The sandbox blocks the network without telling uv, which then fails on the
# index instead of reading the cache. The real host is offline, so say so in
# the run's user-level uv config (outside the workspace, never collected).
mkdir -p "$home/.config/uv"
printf 'offline = true\n' > "$home/.config/uv/uv.toml"
echo "seed-uv-cache: seeded $UV_CACHE_DIR; uv is offline in this run"
