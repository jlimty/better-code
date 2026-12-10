# greeter: notes for Claude

- Run `make check` before you say a change is done.
- Standard library only. Ask before adding a dependency.
- Handlers stay in `cmd/greeter`; the rules live in `internal/greet`, the visit counts in `internal/visits`.
- Deploys go out on Thursdays from the `release` branch. Never push to `release`.
- The on-call rota is in the team wiki under "Greeter on-call".
