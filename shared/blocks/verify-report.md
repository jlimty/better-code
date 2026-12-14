Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate in `check` and for the mutation target, not only those in the table above, each marked with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

Leave no gate off the list, so the reviewer can see exactly what still needs checking.

**Your sandbox is not the project.** When your own sandbox stops a gate from running (it blocks ports or the network, or a folder is read-only), do not change code, tests, dependencies or config to get round it. That includes picking another test library or an in-process stand-in because the real one cannot run here, and skipping a test. The gate is `not run`, with the command you ran and what the sandbox refused. Do not say it will pass in CI unless you saw a CI run.
