#!/bin/sh
# Leaves the workspace empty. Seeds the run's uv cache with the dev tools the
# skill names, so the agent can install and run its own gates offline.
set -eu
sh "$(cd "$(dirname "$0")" && pwd)/../seed-uv-cache.sh"
