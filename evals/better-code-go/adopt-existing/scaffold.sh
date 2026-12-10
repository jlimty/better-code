#!/bin/sh
# Copies the starting repository into the run's empty workspace.
set -eu
cp -R "$(cd "$(dirname "$0")" && pwd)/../fixtures/legacy-service/." .
