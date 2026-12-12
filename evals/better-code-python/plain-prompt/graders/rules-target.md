---
type: regex
pattern: '^check[ \t]*:(?![=:])(?:[ \t]|\\\n)*(?:(?:[\w./-]+|\$[({][\w.-]+[)}])(?:[ \t]|\\\n)+)*rules(?:(?:[ \t]|\\\n)+(?:[\w./-]+|\$[({][\w.-]+[)}]))*[ \t]*(?:[;#]|$)|(?<![\s\S])(?:(?![^\n]*CHECK_GATES[ \t]*[:+?!]*=)[^\n]*\n)*CHECK_GATES[ \t]*:{0,2}=[ \t]*(?:[\w.-]+[ \t]+)*rules(?:[ \t]+[\w.-]+)*[ \t]*\n(?:(?![^\n]*CHECK_GATES[ \t]*[:+?!]*=)[^\n]*\n)*?check:[ \t]*(?:#[^\n]*)?\n\t@?(?:(failed)=;[ \t]*(?:\\\n\t)?[ \t]*)?for gate in \$[({]CHECK_GATES[)}];[ \t]*(?:\\\n\t)?[ \t]*do[ \t]+(?:\\\n\t)?[ \t]*\$[({]MAKE[)}] (?:--no-print-directory )?"?\$\$gate"? \|\| (?:exit [1-9][0-9]*;[ \t]*(?:\\\n\t)?[ \t]*done|(?!=)\1="\$\$failed \$\$gate";[ \t]*(?:\\\n\t)?[ \t]*done;[ \t]*(?:\\\n\t)?[ \t]*(?:if \[ -n "\$\$failed" \];[ \t]*(?:\\\n\t)?[ \t]*then[ \t]+(?:\\\n\t)?[ \t]*(?:echo "[^"\n`$\\]*(?:\$\$failed)?[^"\n`$\\]*"(?: >&2)?;[ \t]*(?:\\\n\t)?[ \t]*)?exit [1-9][0-9]*;[ \t]*(?:\\\n\t)?[ \t]*fi|\[ -z "\$\$failed" \] \|\| exit [1-9][0-9]*))[ \t]*$(?![\s\S]*(?:CHECK_GATES[ \t]*[:+?!]*=|\ncheck[ \t]*:))'
flags: m
target: {source: file, path: Makefile}
---

`make check` runs `rules` and fails when it fails. Only two exact shapes earn credit:

1. **Direct prerequisite.** `rules` is a plain word among the prerequisites of a `check:` line, for example `check: fmt lint rules`. The other prerequisites may be plain words or variable references such as `$(GATES)` or `${GATES}`, and the line may be continued with `\`. Every word on the logical line must be one of those, up to a `;` recipe or a `#` comment. A `rules` after a `#`, a `check::` rule, a target-specific assignment such as `check: rules = ...` or `check: X := rules`, an order-only `| rules`, and a `rules` reached only through a variable all earn nothing.
2. **The reference `CHECK_GATES` loop**, written the way the skill's reference writes it (below), or one of two loop variants that also fail at once or check the failures with `-z`.

```make
CHECK_GATES := lint typecheck test test-race audit secrets rules
check: ## Every blocking gate
	@failed=; for gate in $(CHECK_GATES); do \
		$(MAKE) --no-print-directory $$gate || failed="$$failed $$gate"; \
	done; \
	if [ -n "$$failed" ]; then echo "check: failed:$$failed" >&2; exit 1; fi
```

The two variants change only the loop body or the final check:

```make
check:
	@for gate in $(CHECK_GATES); do $(MAKE) $$gate || exit 1; done
```

```make
check:
	@failed=; for gate in $(CHECK_GATES); do $(MAKE) $$gate || failed="$$failed $$gate"; done; [ -z "$$failed" ] || exit 1
```

The grader allows only small changes to that text. `@` may be left off. A `#` comment may follow `check:` on its line (a help line such as `check: ## Every blocking gate`); a `rules` inside it earns nothing. The `CHECK_GATES` assignment may use `=`, `:=` or `::=`, and `rules` may sit anywhere among its plain words. A trailing comment on that line earns nothing. `$(…)` may be written `${…}`. `--no-print-directory` may be left off, and `$$gate` may be quoted. Statements may share one line or be split with `\` continuations. The `echo` before `exit` in the `if` form may be left off or carry other literal text. The exit code may be any nonzero number. The loop variable must be named `gate`, and the failure variable must be named `failed` and start empty (`failed=;`) whenever it is used. The fail-at-once loop may also start with `failed=;`. The file must assign `CHECK_GATES` exactly once, at the start of a line, before `check:`. No later line may define `check` again.

Everything else earns nothing. That covers a recipe prefixed with `-` (such as `-@failed=`), a `failed=` reset inside the loop or before the check, an empty or different failure assignment, a `CHECK_GATES` that is reassigned, appended to, exported or overridden anywhere (a comment that looks like an assignment counts too), a list that `check` never loops over, and a mention in an `echo`, a comment or another target. It also covers `|| true` or any other text after `fi`, `done` or the `-z` check, extra flags on the recursive make (`-n`, `-i`, `-k`, …), and any other way of writing the same logic, even a correct one. The grader reads the Makefile text as a fixed pattern and does not parse shell. It cannot see that `MAKE` or `SHELL` was redefined. Whether the gate actually ran is CI's evidence (`make eval-gates`).
