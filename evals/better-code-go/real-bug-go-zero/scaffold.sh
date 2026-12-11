#!/bin/sh
# Puts go-zero (MIT, https://github.com/zeromicro/go-zero) in the run's empty
# workspace at the commit before the fix for issue #1969, then seeds the Go
# module cache so the agent can build and test offline. The task was picked from
# Multi-SWE-bench (https://github.com/multi-swe-bench/multi-swe-bench).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=af05219b70c5e18542ebb499b18a1dff6ffacc6d
sum=b95b6a4c182bade3639ee1705fb6665acc1811f9ac0d4cdd27865d9907eed0fb
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/zeromicro/go-zero/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: go-zero archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
sh "$here/../seed-go-cache.sh"
