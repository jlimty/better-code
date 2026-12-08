// Copy to eslint.config.mjs. Type-aware lint for a TypeScript 6.0 project:
// typescript-eslint's strictTypeChecked, SonarJS's recommended rules (cognitive
// complexity, identical branches, dead stores and other bug patterns), plus the
// rules that make "never drop an error" checkable. Add the project's own rules
// below; do not remove these.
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
