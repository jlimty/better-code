#!/bin/sh
# Puts Dark Reader (MIT, https://github.com/darkreader/darkreader) in the run's
# empty workspace at the commit before the fix for issue #7238, seeds the npm
# cache with everything its package-lock.json pins, and installs node_modules
# from it, as a contributor's checkout would have. The task was picked from
# Multi-SWE-bench (https://github.com/multi-swe-bench/multi-swe-bench).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=991883df4d5910851130e3dc0e21fcbce604ea7d
sum=9b63600af95ef756a3f8e278abc04d13a73cbe4ed6476457c92571c7246f48a0
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/darkreader/darkreader/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: darkreader archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
sh "$here/../seed-npm-cache.sh"
# From the cache just seeded in a `claude plugin eval` run (the workspace is
# <home>/cwd); elsewhere (scripts/eval-agent.sh drops the seed line) from npm's
# own cache. No dependency's install scripts run.
unset NODE_ENV
if [ "$(basename "$(pwd)")" = cwd ]; then
  npm_config_cache="$(cd .. && pwd)/.npm"
  export npm_config_cache
fi
npm ci --prefer-offline --ignore-scripts --include=dev --no-audit --no-fund --no-update-notifier --loglevel=error > /dev/null
