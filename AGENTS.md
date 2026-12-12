# Working in this repository

Maintainer docs: [docs/contributing.md](docs/contributing.md). Run `make check` before you commit.

## Running evals

- Run evals only through the make targets: `make eval`, `make eval-full`, `make eval-agent AGENT=<name>` (or `eval-muse`, `eval-agy`), then `make eval-gates` or `make eval-gates-agent`. They put their output under `evals/<skill>/results/`, which git ignores, and clean up after themselves. See [docs/evals/other-agents.md](docs/evals/other-agents.md).
- Do not write a harness of your own for a run the make targets can do. If one is truly needed (a step they cannot do, such as an agent's desktop app), keep all of its files under `evals/<skill>/results/<name>/` in this checkout, never in the home folder or anywhere else outside the repository. When the run is done, keep only its report (`REPORT.md`, the commit it ran at) and delete the rest: workspaces, traces, installed dependencies and caches.
- Never use the host's own services for an eval run: no databases on a PostgreSQL server already running on this machine, and no containers or ports left running. A run that needs a database starts its own and removes it, or records that the check could not run. `make eval-agent` names any database that appeared on the local PostgreSQL server during its runs; drop the ones the runs made, and leave any other alone (`EVAL_DROP_DBS=1` drops them all, so use it only when nothing else is creating databases).
- Before you report an eval as done, list what the run left outside `evals/<skill>/results/` and remove it.
