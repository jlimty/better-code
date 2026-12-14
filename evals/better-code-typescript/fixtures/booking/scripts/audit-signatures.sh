#!/bin/sh
# The signature half of the audit gate: `npm audit signatures`, which checks
# the registry signature (and any attestations) of every installed package.
# Copy to scripts/audit-signatures.sh and call it from package.json, after
# both advisory audits:
#   "audit": "npm audit --omit=dev --audit-level=moderate && npm audit --audit-level=high && sh scripts/audit-signatures.sh"
# Run from the repository root, after `npm ci`.
#
# This script is for a project installed with npm: it calls npm, and its one
# retry answers an npm error. Do not copy it into a project on another package
# manager. There, use that manager's own signature check where it has one, and
# list this half of the gate as `not available` where it has none. Read from
# the official pages on 13 December 2026: pnpm documents `pnpm audit
# signatures` (registry signatures, added in pnpm 11.1), and neither `yarn npm audit` nor
# `bun audit` documents one. A pnpm without the command (11.0.0 and earlier,
# tried the same day) runs a plain `pnpm audit` and exits 0, so go by its
# output: it must end with a count of verified signatures.
#
# npm stops with `code EMISSINGSIGNATUREKEY` when it has no registry public
# key for a package's signature or attestations, for example (npm 10.9.9):
#   npm error @rollup/plugin-json@6.2.0 has attestations but no corresponding public key(s) can be found
# The message may name no key id. npm stops at the first such package, so
# others may be affected too. That one error gets one retry, against the same
# registry, with an empty npm cache; npm reruns the full audit. A fresh local
# cache cannot fix incomplete registry metadata (npm/cli#10300), so a second
# failure fails the gate.
#
# Nothing else is retried. An invalid signature, a missing signature, an
# expired key, a network error or any other failure fails the gate at once
# with npm's own output and exit status.
set -eu

# An explicit template: without one, macOS mktemp ignores TMPDIR, and the
# gate fails where only TMPDIR is writable (sandboxes, some CI runners).
tmp=$(mktemp -d "${TMPDIR:-/tmp}/audit-signatures.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

status=0
npm audit signatures > "$tmp/out.txt" 2>&1 || status=$?
cat "$tmp/out.txt"
[ "$status" -ne 0 ] || exit 0

# npm 10 and later print "npm error code X", npm 9 and earlier "npm ERR! code X".
if ! grep -Eq '^npm (error|ERR!) code EMISSINGSIGNATUREKEY[[:space:]]*$' "$tmp/out.txt"; then
  exit "$status"
fi

echo "audit-signatures: EMISSINGSIGNATUREKEY: npm found no public key for a signature or attestation; retrying once with an empty npm cache" >&2
if npm audit signatures --cache "$tmp/cache"; then
  echo "audit-signatures: the retry (a full npm audit signatures) passed" >&2
  exit 0
fi
cat >&2 <<'EOF'
audit-signatures: signature verification failed twice. The gate stays failed.
  npm's error names the package and may name no key id. A fresh local cache
  cannot fix incomplete registry metadata (npm/cli#10300); report it to the
  package owner or registry, or rerun `npm run audit` later.
  Do not remove or skip `npm audit signatures`.
EOF
exit 1
