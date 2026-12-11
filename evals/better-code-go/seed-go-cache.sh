#!/bin/sh
# Downloads every module the workspace's Go packages and their tests import into
# the run's module cache, so an agent in the offline sandbox can build and test
# a fixture that has dependencies (the sandbox cannot reach the Go proxy).
#
#   sh seed-go-cache.sh      (from a case's scaffold, in the run's workspace)
#
# The workspace is <home>/cwd and the agent's Go uses <home>/go/pkg/mod (its
# HOME is <home>, GOPATH unset). This runs as the operator with network, before
# the agent starts. Nothing in the workspace changes. scripts/eval-agent.sh
# drops this line for agents whose sandbox reaches the proxy.
set -eu

[ "$(basename "$(pwd)")" = cwd ] || {
  echo "seed-go-cache: expected to run in <home>/cwd, not $(pwd)" >&2
  exit 1
}
[ -f go.mod ] || { echo "seed-go-cache: no go.mod in $(pwd)" >&2; exit 1; }
home=$(cd .. && pwd)
GOMODCACHE="$home/go/pkg/mod" GOFLAGS=-mod=readonly GOTOOLCHAIN=local \
  go list -deps -test ./... > /dev/null
