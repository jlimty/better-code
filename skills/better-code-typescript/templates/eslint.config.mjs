// Copy to eslint.config.mjs. Type-aware lint for a TypeScript 6.0 project:
// typescript-eslint's strictTypeChecked, SonarJS's recommended rules (cognitive
// complexity, identical branches, dead stores and other bug patterns), plus the
// rules that make "never drop an error" checkable, and rules that make every
// coverage ignore visible. Add the project's own rules below; do not remove these.
import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import sonarjs from "eslint-plugin-sonarjs";
import tseslint from "typescript-eslint";

export default defineConfig(
	{ ignores: ["dist/", "coverage/", "reports/", ".stryker-tmp/"] },
	js.configs.recommended,
	tseslint.configs.strictTypeChecked,
	sonarjs.configs.recommended,
	{
		languageOptions: {
			parserOptions: {
				// Every .ts file ESLint sees (vitest.config.ts too) must be in tsconfig.json's "include".
				projectService: true,
				tsconfigRootDir: import.meta.dirname,
			},
		},
		linterOptions: { reportUnusedDisableDirectives: "error" },
		rules: {
			// A caught error is used: logged, checked, or rethrown with { cause }.
			"@typescript-eslint/no-unused-vars": ["error", { caughtErrors: "all" }],
			"preserve-caught-error": ["error", { requireCatchParameter: true }],
			"no-empty": ["error", { allowEmptyCatch: false }],
			// A coverage-ignore comment needs an eslint-disable-next-line for this rule
			// with a reason (-- <reason>) and a row in docs/ai-review-log.md. "stop" is
			// not listed: it ends a block whose "start" already carries the reason.
			"no-warning-comments": [
				"error",
				{
					terms: [
						"v8 ignore next", "v8 ignore start", "v8 ignore if", "v8 ignore else", "v8 ignore file",
						"c8 ignore next", "c8 ignore start", "c8 ignore if", "c8 ignore else", "c8 ignore file",
						"istanbul ignore",
					],
					location: "anywhere",
				},
			],
			"no-restricted-syntax": [
				"error",
				{
					selector: "CatchClause[param=null]",
					message: "Bind the error (catch (error)) and use it: log it, check it, or rethrow with { cause: error }.",
				},
				{
					selector: "CallExpression[callee.property.name='catch'] > :function[params.length=0]",
					message: "A .catch handler that takes no error discards it. Log it, map it, or let it propagate.",
				},
				{
					selector: "Property[key.name='coverage'] > ObjectExpression > Property[key.name='exclude']",
					message:
						"coverage.exclude takes source out of the coverage floor. Test it; if it truly cannot be, disable this line with a reason and log it in docs/ai-review-log.md.",
				},
			],
		},
	},
	{
		// Plain JavaScript (config and gate scripts) has no types to check.
		files: ["**/*.mjs", "**/*.js"],
		extends: [tseslint.configs.disableTypeChecked],
		languageOptions: { globals: { console: "readonly", process: "readonly", URL: "readonly" } },
	},
);
