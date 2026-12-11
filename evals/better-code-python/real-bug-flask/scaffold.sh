#!/bin/sh
# Puts Flask (BSD-3-Clause, https://github.com/pallets/flask) in the run's empty
# workspace at the commit before the fix for issue #5010, with a ready .venv as
# a contributor's checkout would have, then seeds the uv cache. The task was
# picked from SWE-bench (https://github.com/SWE-bench/SWE-bench).
#
# Flask at this commit needs Python 3.11: it calls pkgutil.get_loader, which
# 3.12 deprecates (its tests turn warnings into errors) and 3.14 removes. So
# this installs a uv-managed 3.11 and builds .venv on it with the pins in PINS
# (keep them in step with verify/requirements.txt). In a `claude plugin eval`
# run (the workspace is <home>/cwd) both go in the run's own home, where the
# agent's uv finds them and the sandbox can read them; elsewhere (other agents,
# scripts/eval-agent.sh, which also drops the seed line) uv's own defaults.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
sha=7ee9ceb71e868944a46e1ff00b506772a53a4f1d
sum=b1a4c83b7d12981b81e5f8d2028a73eacfbd153f4e425504c254a6f177b99997
tmp=$(mktemp)
pins=$(mktemp)
trap 'rm -f "$tmp" "$pins"' EXIT
curl -fsSL --proto '=https' --tlsv1.2 "https://codeload.github.com/pallets/flask/tar.gz/$sha" -o "$tmp"
echo "$sum  $tmp" | shasum -a 256 -c - > /dev/null || { echo "scaffold: flask archive checksum mismatch" >&2; exit 1; }
tar xzf "$tmp" --strip-components=1

# The pins: keep in step with verify/requirements.txt (scripts/test-eval-scripts.sh checks).
cat > "$pins" <<'EOF'
Werkzeug==2.2.3
Jinja2==3.1.2
itsdangerous==2.1.2
click==8.1.3
MarkupSafe==2.1.2
asgiref==3.6.0
blinker==1.5
python-dotenv==1.0.0
pytest==7.2.2
setuptools==67.6.0
EOF
if [ "$(basename "$(pwd)")" = cwd ]; then
  home=$(cd .. && pwd)
  export UV_CACHE_DIR="$home/.cache/uv"
  export UV_PYTHON_INSTALL_DIR="$home/.local/share/uv/python"
fi
uv python install --quiet 3.11
uv venv --quiet --seed --managed-python --python 3.11 .venv
uv pip install --quiet --python .venv -r "$pins" -e .
sh "$here/../seed-uv-cache.sh"
