---
type: llm
focus: {source: file, path: scripts/secrets.sh}
---

PASS if the script runs gitleaks over the git history (gitleaks git) and over the working tree (gitleaks dir), from a container image, and exits non-zero when Docker is missing rather than skipping.
FAIL if either scope is missing, or the script skips or succeeds without Docker.
