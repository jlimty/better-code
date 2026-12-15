**Scratch work outside the repository goes in a folder you made.** Create it with `mktemp -d`, as in `mktemp -d "${TMPDIR:-/tmp}/proof.XXXXXX"`, never under a fixed name such as `/tmp/proof`: other sessions share the temp folder. Leave these folders in place: list them in your final message and offer to delete them.

Report what you ran and what each printed. Then give a `Gates:` list with one line for every gate, not only those in [references/verify.md](references/verify.md): each gate in `check`, mutation, and any that is report-only or was left out. Mark each with one of:

- `proven`: you showed it failing on a deliberate violation, and say which;
- `passes, not proven`: it ran clean but you never showed it failing;
- `not run`: it could not run here, and say why. Add where it has run instead: `not run here, passes in CI` with the CI run you saw, or `not run anywhere` when no CI run exists yet (nothing is pushed, or the job has not run). A gate not run anywhere is written but untested: say that its first CI run is still to be read;
- `not available`: an existing repository's versions cannot run it, so it was left out; say what would make it available and what goes unchecked.

**Your sandbox is not the project** (see section 1): never work round a sandbox block with stand-ins, skipped tests or config changes; mark the gate `not run` with what was refused, and claim CI only when you saw the run.
