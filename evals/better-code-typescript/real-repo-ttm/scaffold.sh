#!/bin/sh
# Puts tweet-to-markdown (MIT, https://github.com/kbravh/tweet-to-markdown), a
# CLI that saves tweets as Markdown, in the run's empty workspace at a pinned
# commit, as it is: no ESLint config though ESLint is listed, no CI, no
# coverage gate, `noImplicitAny` but not `strict`, tests that pass only in the
# author's time zone, about 64% statement coverage.
#
# Its own dependencies (yarn.lock, from 2023) have 45 advisories, 5 of them in
# runtime packages, which the offline sandbox lets the agent neither see nor
# fix. So fixture/ replaces package.json and adds a package-lock.json: every
# dependency it already had, bumped to a version with no high advisory (none
# at all at runtime), with npm in place of yarn (yarn.lock goes) and
# @vitest/coverage-v8 in place of c8 (Vitest 4's coverage provider). Current
# Vite no longer resolves the tests' root imports ('src/...'), so it also adds
# a three-line vitest.config.ts alias. No source or test file changes: the
# tests and the Rollup build behave as before. Re-pin fixture/ (npm 11:
# npm 10 cannot resolve Vitest 4's peers) if an advisory lands in it.
#
# Then seeds the npm cache with everything the lock pins and installs
# node_modules from it, as a contributor's checkout would have.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=0f179a4b4553822407d22a8bb95b2fcc0ea724f9
sum=f8e5bf287e9b024e7763be109b16821bdef5d45d93a29f2d8420ca93f24f8974
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/kbravh/tweet-to-markdown/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: tweet-to-markdown archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
rm yarn.lock
cp "$here/fixture/package.json" "$here/fixture/package-lock.json" "$here/fixture/vitest.config.ts" .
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
