#!/bin/sh
# Puts grip (MIT, https://github.com/joeyespo/grip), a GitHub-flavoured
# Markdown previewer, in the run's empty workspace at a pinned commit, as it
# is: setup.py and loose requirements files, a loose flake8 config, no types,
# no coverage gate, Travis CI only, two `except Exception` blocks, about 57%
# statement coverage. A contributor's checkout would also have a ready .venv:
# this builds one with `pip install -e .[tests]` at PINS, every one a version
# with no known advisories when picked, because the offline sandbox lets the
# agent neither fetch a fix nor run pip-audit. Re-pin here if an advisory
# lands in one of them. Then seeds the uv cache with the same pins, so the
# agent can write a pyproject.toml and `uv lock` offline.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=a3f0ab5c8942ac15cf68f790b80c0a43b3a4c71e
sum=9dfd0ca04475a8e443331ddba92f5dc8b49d51d31ff36c937442c8a039655f14
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/joeyespo/grip/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: grip archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1

PINS="blinker==1.9.0 certifi==2026.11.20 charset-normalizer==3.5.3 click==8.5.1
docopt==0.6.2 flake8==7.5.0 flask==3.1.3 idna==3.22 iniconfig==2.3.1
itsdangerous==2.2.0 jinja2==3.1.6 markdown==3.11.4 markupsafe==3.0.4
mccabe==0.7.0 packaging==26.4 path-and-address==2.0.1 pluggy==1.7.0
pycodestyle==2.15.0 pyflakes==4.1.0 pygments==2.21.0 pytest==9.2.0
pyyaml==6.0.4 requests==2.34.2 responses==0.26.3 urllib3==2.8.0 werkzeug==3.1.9"
if [ "$(basename "$(pwd)")" = cwd ]; then
  home=$(cd .. && pwd)
  export UV_CACHE_DIR="$home/.cache/uv"
fi
uv venv --quiet --seed .venv
# Wheels only, so no setup script runs, except the two pins PyPI has only as
# source (docopt, path-and-address) and grip itself (the editable install).
# shellcheck disable=SC2086 # PINS is a word list
uv pip install --quiet --python .venv --only-binary :all: --no-binary docopt --no-binary path-and-address $PINS -e .
SEED_UV_EXTRA=$PINS sh "$here/../seed-uv-cache.sh"
