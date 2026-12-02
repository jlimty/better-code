#!/bin/sh
# Fills the run's npm cache with the tools the skill tells agents to install, so
# an agent in the offline sandbox can still `npm install --save-dev eslint ...`
# and run its own lint, type, test and coverage gates. Without this it can
# install nothing and never sees its lint findings until the CI gate check.
#
#   sh seed-npm-cache.sh      (from a case's scaffold, in the run's workspace)
#
# The workspace is <home>/cwd and the agent's npm uses <home>/.npm. This runs
# as the operator with network, before the agent starts. It installs a
# throwaway project into that cache (packuments and tarballs) with install
# scripts off, then deletes the project. Nothing is left in the workspace.
#
# Only packages the skill names are seeded: TypeScript 6.0, ESLint and
# typescript-eslint, Vitest and its coverage provider, StrykerJS, the
# @types/node lines an agent may pick, and two tools agents reach for to
# format and run TypeScript (prettier, tsx). When the workspace already holds
# a project with a package-lock.json (a case's fixture), everything that lock
# pins is seeded too, so `npm ci` works. Runtime dependencies an agent picks
# itself stay uninstallable offline.
set -eu

ws=$(pwd)
home=$(cd .. && pwd)
[ "$(basename "$(pwd)")" = cwd ] || {
  echo "seed-npm-cache: expected to run in <home>/cwd, not $(pwd)" >&2
  exit 1
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export npm_config_cache="$home/.npm"
export npm_config_ignore_scripts=true
export npm_config_audit=false
export npm_config_fund=false
export npm_config_update_notifier=false

seed() {
  dir=$tmp/$1
  shift
  mkdir -p "$dir"
  printf '{"name":"seed","version":"0.0.0","private":true}\n' > "$dir/package.json"
  (cd "$dir" && npm install --save-dev --save-exact --no-package-lock --loglevel=error "$@" > /dev/null)
}
seed tools typescript@6.0 eslint @eslint/js typescript-eslint vitest @vitest/coverage-v8 \
  @stryker-mutator/core @stryker-mutator/vitest-runner prettier tsx
# One @types/node per line an agent may target (the host's Node and the LTS lines).
for v in 22 24 26; do seed "types-$v" "@types/node@$v"; done

# A fixture's own lock: every tarball it pins, into a throwaway copy, so
# `npm ci` works offline. No install scripts run as the operator.
if [ -f "$ws/package-lock.json" ]; then
  mkdir "$tmp/ws"
  cp "$ws/package.json" "$ws/package-lock.json" "$tmp/ws/"
  [ ! -f "$ws/.npmrc" ] || cp "$ws/.npmrc" "$tmp/ws/"
  (cd "$tmp/ws" && npm ci --loglevel=error > /dev/null)
fi

# The sandbox blocks the network without telling npm, which then retries and
# times out instead of reading the cache. The real host is offline, so say so
# in the run's user-level npm config (outside the workspace, never collected).
printf 'offline=true\naudit=false\nfund=false\nupdate-notifier=false\n' > "$home/.npmrc"
echo "seed-npm-cache: seeded $npm_config_cache; npm is offline in this run"
