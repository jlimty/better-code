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

# In a linked git worktree, .git is a file that points at the main checkout's
# .git directory, outside this folder. Mount that directory at its own path
# too, or the history scan cannot read the repository. In an ordinary checkout
# it is ./.git and the extra mount changes nothing.
git_common=$(git rev-parse --path-format=absolute --git-common-dir 2> /dev/null) || git_common=
# git before 2.31 prints the option back instead of a path.
[ -n "$git_common" ] && [ -d "$git_common" ] || {
  echo "secrets: not a git repository, or git is older than 2.31" >&2
  exit 1
}

# As the caller's uid, so git accepts the read-only mounted repository.
gitleaks() {
  docker run --rm --user "$(id -u):$(id -g)" \
    -v "$PWD:/repo:ro" -v "$git_common:$git_common:ro" -w /repo "$image" "$@"
}
gitleaks git --redact -v .
gitleaks dir --redact -v --config scripts/gitleaks-worktree.toml .
