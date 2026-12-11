#!/bin/sh
# Puts hey (Apache-2.0, https://github.com/rakyll/hey), an HTTP load generator,
# in the run's empty workspace at a pinned commit, as it is: no lint, files not
# gofmt'd, unchecked errors, tests in one of its two packages. One change: its
# golang.org/x/net and golang.org/x/text are bumped to versions with no known
# vulnerabilities, because the offline sandbox lets the agent neither fetch a
# fix nor run govulncheck; at the pinned versions hey has 12 reachable ones.
# Re-pin here if a new vulnerability lands in these. Then seeds the Go module
# cache so the agent can build and test offline.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=5626f79b8698df6daf9b25799c9805c6acc96740
sum=83a42171e8f78af9a289f81a2293aabe602b15aa2091520958857aa075f56cfd
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/rakyll/hey/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: hey archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1
GOTOOLCHAIN=local GOFLAGS=-mod=mod go get golang.org/x/net@v0.65.0 golang.org/x/text@v0.45.0 > /dev/null 2>&1
GOTOOLCHAIN=local go mod tidy > /dev/null 2>&1
sh "$here/../seed-go-cache.sh"
