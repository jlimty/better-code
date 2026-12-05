# Pins the OSV-Scanner image that `make deps` and CI run. Copy to
# tools/osv-scanner/Dockerfile. Dependabot (docker ecosystem, directory
# /tools/osv-scanner) opens a pull request when a new release or digest appears.
FROM ghcr.io/google/osv-scanner:v2.7.1@sha256:a70ffffc2bfd33482953e5d6b64c6fcdb30239717a07b0f0d3ab2859ce3e4cde

# Never run as root. `make deps` runs the image with --user set to the caller's
# uid:gid; this covers anyone who builds and runs the image directly.
USER 65534:65534
