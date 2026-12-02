---
type: regex
pattern: '^FROM\s+\S*gitleaks\S*@sha256:[0-9a-f]{64}'
flags: m
target: {source: file, path: tools/gitleaks/Dockerfile}
---

The secrets gate runs the gitleaks image pinned by digest, named in
tools/gitleaks/Dockerfile so Dependabot keeps it current.
