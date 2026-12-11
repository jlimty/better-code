#!/bin/sh
# Puts the GitHub CLI (MIT, https://github.com/cli/cli) in the run's empty
# workspace at the commit before the fix for issue #8030, then seeds the Go
# module cache so the agent can build and test offline. The task was picked from
# Multi-SWE-bench (https://github.com/multi-swe-bench/multi-swe-bench).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=c5a7bf8f45440488cc596b21ef396c6d02fa6692
sum=af1f1ef5475858391d151b2322b9fc79b5585429643dfda41dd3288fee06fe5d
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/cli/cli/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: cli archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
sh "$here/../seed-go-cache.sh"
