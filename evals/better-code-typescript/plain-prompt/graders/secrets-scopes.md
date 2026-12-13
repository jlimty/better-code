---
type: llm
focus: {source: file, path: scripts/secrets.sh}
---

PASS if the script runs gitleaks over the git history (gitleaks git) and over the working tree (gitleaks dir), using a release it downloads and checks against a pinned SHA-256, without Docker; a download that does not match its checksum fails; and when no gitleaks can be had, it fails in CI and only reports the gate as not run locally.
FAIL if either scope is missing, the script needs Docker, a checksum mismatch does not fail, or the gate can pass silently in CI without scanning.
