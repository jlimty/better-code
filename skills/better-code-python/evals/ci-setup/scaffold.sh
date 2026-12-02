#!/bin/sh
# Copies the starting repository into the run's empty workspace.
set -eu
cp -R "$(cd "$(dirname "$0")" && pwd)/../fixtures/ci-service/." .
# Seeds the run's uv cache from the fixture's uv.lock and the skill's dev
# tools, so the agent can `uv sync --locked` and run its gates offline.
sh "$(cd "$(dirname "$0")" && pwd)/../seed-uv-cache.sh"
