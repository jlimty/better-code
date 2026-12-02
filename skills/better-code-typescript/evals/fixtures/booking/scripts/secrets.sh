#!/bin/sh
# The secrets gate: gitleaks over git history and over the working tree, so a
# secret is caught before it is committed. Copy to scripts/secrets.sh and call
# it from package.json ("secrets": "sh scripts/secrets.sh").
#
# gitleaks runs as the official container image pinned by digest in
# tools/gitleaks/Dockerfile (Dependabot's docker ecosystem keeps it current).
# It needs Docker. Without Docker the gate fails: a missing tool is not a pass.
# Run from the repository root: the worktree allowlist matches relative paths.
set -eu

image=$(sed -n 's/^FROM //p' tools/gitleaks/Dockerfile)
[ -n "$image" ] || { echo "secrets: no FROM line in tools/gitleaks/Dockerfile" >&2; exit 1; }
command -v docker > /dev/null 2>&1 || {
  echo "secrets: docker not found. This gate needs Docker (CI runners have it); it does not skip." >&2
  exit 1
}

# As the caller's uid, so git accepts the read-only mounted repository.
gitleaks() {
  docker run --rm --user "$(id -u):$(id -g)" -v "$PWD:/repo:ro" -w /repo "$image" "$@"
}
gitleaks git --redact -v .
gitleaks dir --redact -v --config scripts/gitleaks-worktree.toml .
