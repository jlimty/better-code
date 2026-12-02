#!/bin/sh
# Copies the starting repository into the run's empty workspace.
set -eu
cp -R "$(cd "$(dirname "$0")" && pwd)/../fixtures/ci-service/." .
# Seeds the run's npm cache from the fixture's package-lock.json and the
# skill's dev tools, so the agent can `npm ci` and run its gates offline.
sh "$(cd "$(dirname "$0")" && pwd)/../seed-npm-cache.sh"
