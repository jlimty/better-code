# Pins the gitleaks image that `npm run secrets` and CI run. Copy to
# tools/gitleaks/Dockerfile. Dependabot (docker ecosystem, directory
# /tools/gitleaks) opens a pull request when a new release or digest appears.
FROM ghcr.io/gitleaks/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f

# Never run as root. `scripts/secrets.sh` runs the image with --user set to the
# caller's uid:gid (so git accepts the mounted repository); this covers anyone
# who builds and runs the image directly.
USER 65534:65534
