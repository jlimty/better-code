# Parcel desk

- Use pnpm. Do not add another lock file.
- `pnpm test` runs the unit tests. The integration tests need `DATABASE_URL` and are skipped without it.
- `pnpm run check` is the licence audit. It runs before a release, not on every change.
- Design notes live in `docs/design/`, one dated file per feature.
- Money is in whole cents. Never use floating point for a price.
- `fly.toml` is owned by the platform team. Ask before changing it.
