## What and why

<!-- One or two sentences. Name the rule IDs from docs/spec.md this change implements or alters. -->

## High-risk areas touched (the reviewer reads these line by line)

- [ ] time or time zones
- [ ] concurrency, SQL, transactions or migrations
- [ ] input validation or configuration/secrets
- [ ] CI gates, Dependabot or deploy settings
- [ ] a new dependency
- [ ] a departure from docs/spec.md
- [ ] none of the above

Files and lines to read: <!-- e.g. src/bookings/repository.ts:20-45 -->

## Evidence

- [ ] `npm run check` passes locally (paste the last lines), or say which gate could not run and why
- [ ] every new test names its rule ID
- [ ] a new or changed gate was shown failing on a deliberate violation
- [ ] `README.md`, `docs/spec.md` and `docs/ai-review-log.md` are updated where this change affects them
