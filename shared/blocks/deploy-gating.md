Deploy only from `main` and only after every required check has passed:

- **A platform that watches the repo** (Render, Railway, Fly with GitHub integration): turn on its "wait for checks" setting, for example Render's `autoDeployTrigger: checksPass` in `render.yaml`. Report-only jobs must exit 0 for this to work.
- **A deploy job in the same workflow**: `needs:` every required job, `if: github.ref == 'refs/heads/main' && github.event_name == 'push'`, and a GitHub `environment:` with protection rules for production.
- **Only a stub deploy command exists**: omit the deploy job. In a workflow comment, name the stub command and say that a future deploy job must depend on every required check and run only on pushes to `main`.
- Secrets for the deploy live in the platform or the GitHub environment, declared without values in the repo (for example `sync: false` in `render.yaml`).
