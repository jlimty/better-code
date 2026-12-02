#!/bin/sh
# Leaves the workspace empty. Seeds the run's npm cache with the dev tools the
# skill names, so the agent can install and run its own gates offline.
set -eu
sh "$(cd "$(dirname "$0")" && pwd)/../seed-npm-cache.sh"
