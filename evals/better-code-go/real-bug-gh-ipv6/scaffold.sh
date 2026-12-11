#!/bin/sh
# Puts the GitHub CLI (MIT, https://github.com/cli/cli) in the run's empty
# workspace at the commit before the fix for issue #8893, then seeds the Go
# module cache so the agent can build and test offline. The task was picked from
# Multi-SWE-bench (https://github.com/multi-swe-bench/multi-swe-bench).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=ec812a16f77df5f196189e9871722b9b601143bc
sum=d567c1cf97bf10f61bc001aed0cfe3578ee067f1619b582555b917a31485a40d
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/cli/cli/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: cli archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
sh "$here/../seed-go-cache.sh"
