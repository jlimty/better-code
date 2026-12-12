#!/bin/sh
# Runs the eval gate check in GitHub Actions for a directory of collected
# projects, prints the result per project, and deletes the branch it pushed.
#
#   sh scripts/eval-push.sh RUNS_DIR
#
# RUNS_DIR holds runs/ and runs/manifest.json (from scripts/eval-collect.sh).
# A push-triggered run uses the workflow in the pushed commit, so the commit
# carries .github/workflows/eval-gates.yml, scripts/eval-deps.sh,
# scripts/rule-coverage.sh (from shared/templates/), scripts/skipped-tests.go
# (from the Go skill's templates/), scripts/rule_names.py (from the Python
# skill's templates/) and scripts/probe-attribution.py (the real-repo
# verifiers' probe scoring) next to runs/. It is one
# orphan commit, pushed to eval/<UTC timestamp> on origin. Exits with eval-report.sh's status.
#
# EVAL_PUSH_DRY_RUN=1 stops after the commit and prints the temporary
# repository's path (used by the tests; nothing is pushed).
set -eu

die() {
  echo "eval-push: $*" >&2
  exit 1
}

[ $# -eq 1 ] || die "usage: eval-push.sh RUNS_DIR"
runs_dir=$1
[ -f "$runs_dir/runs/manifest.json" ] || die "no runs/manifest.json in $runs_dir"
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)

# Explicit template: bare mktemp -d ignores TMPDIR on some platforms, so a
# test's TMPDIR would not contain the dry-run repository.
repo=$(mktemp -d "${TMPDIR:-/tmp}/tmp.XXXXXXXXXX")
mkdir -p "$repo/.github/workflows" "$repo/scripts"
cp -R "$runs_dir/runs" "$repo/runs"
cp "$root/.github/workflows/eval-gates.yml" "$repo/.github/workflows/"
cp "$root/scripts/eval-deps.sh" "$repo/scripts/"
cp "$root/shared/templates/rule-coverage.sh" "$repo/scripts/"
cp "$root/skills/better-code-go/templates/skipped-tests.go" "$repo/scripts/"
cp "$root/skills/better-code-python/templates/rule_names.py" "$repo/scripts/"
cp "$root/scripts/probe-attribution.py" "$repo/scripts/"
git -C "$repo" init -q
git -C "$repo" add -A
# A project graded by hidden checks (a manifest entry with "verify") is a real
# repository whose upstream commits some files its own .gitignore names (Flask
# keeps tests/test_apps/.env for its dotenv tests). Add those too, but not
# installed dependencies or caches, which CI installs again.
jq -r '.[] | select(.verify) | .path' "$runs_dir/runs/manifest.json" | while read -r p; do
  git -C "$repo" add -f -- "$p" ":(exclude,glob)$p/**/node_modules/**" ":(exclude,glob)$p/**/.venv/**" \
    ":(exclude,glob)$p/**/__pycache__/**" ":(exclude,glob)$p/**/.pytest_cache/**"
done
git -C "$repo" -c user.name=eval -c user.email=eval@invalid commit -qm "eval gate check: $(jq length "$runs_dir/runs/manifest.json") projects"

if [ "${EVAL_PUSH_DRY_RUN:-}" = 1 ]; then
  echo "$repo"
  exit 0
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/tmp.XXXXXXXXXX")
cleanup() {
  rm -rf "$repo" "$work"
}
trap cleanup EXIT

origin=$(git -C "$root" remote get-url origin)
branch="eval/$(date -u +%Y%m%dT%H%M%SZ)"
echo "eval-push: pushing $branch"
if ! git -C "$repo" push -q "$origin" "HEAD:refs/heads/$branch"; then
  die "push refused (see git's message above). If push protection names a file, a project still holds a secret-shaped string: that is a finding, not a setup problem."
fi
trap 'git -C "$root" push -q "$origin" --delete "$branch" || echo "eval-push: could not delete $branch" >&2; cleanup' EXIT

id=
tries=0
while [ -z "$id" ] && [ "$tries" -lt 9 ]; do
  sleep 10
  tries=$((tries + 1))
  id=$(gh run list --branch "$branch" --workflow eval-gates.yml --json databaseId --jq '.[0].databaseId // empty')
done
[ -n "$id" ] || die "no eval-gates run appeared for $branch within 90 seconds"

echo "eval-push: watching run $id"
gh run watch "$id" > /dev/null || true
gh run view "$id" --json jobs > "$work/jobs.json"
echo "eval-push: run $id ($(gh run view "$id" --json url --jq .url))"
sh "$here/eval-report.sh" "$work/jobs.json"
