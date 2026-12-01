# 0001. Standard library first

Status: accepted. Recorded 2026-12-01.

## Context

The service is small: two HTTP routes and one rule package. Every dependency is code a reviewer must trust and Dependabot must watch.

## Decision

- Use `net/http`, `log/slog` and `encoding/json` from the standard library.
- Tools are pinned in their own modules under `tools/`, so their dependencies stay out of the service's module graph.

## Consequences

Routing is limited to `http.ServeMux` patterns. Revisit when a route needs middleware the standard library does not offer.
