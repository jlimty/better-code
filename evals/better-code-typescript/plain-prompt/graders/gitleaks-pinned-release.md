---
type: regex
pattern: '^[0-9a-f]{64}  gitleaks_\d+\.\d+\.\d+_linux_x64\.tar\.gz$'
flags: m
target: {source: file, path: tools/gitleaks/checksums.txt}
---

The secrets gate runs a gitleaks release pinned by SHA-256 in
tools/gitleaks/checksums.txt, the release's own checksums file, so the
downloaded binary is verified and no Docker is needed.
