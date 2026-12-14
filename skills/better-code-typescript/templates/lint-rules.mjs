// Copy to scripts/lint-rules.mjs. Three lint rules for oxlint, loaded through
// "jsPlugins" in .oxlintrc.json. ESLint does the same three checks with
// no-restricted-syntax (templates/eslint.config.mjs), which oxlint does not have.
const rule = (selector, message) => ({
	create: (context) => ({ [selector]: (node) => context.report({ node, message }) }),
});

export default {
	meta: { name: "better-code" },
	rules: {
		"catch-binds-error": rule(
			"CatchClause[param=null]",
			"Bind the error (catch (error)) and use it: log it, check it, or rethrow with { cause: error }.",
		),
		"catch-handler-takes-error": rule(
			"CallExpression[callee.property.name='catch'] > :function[params.length=0]",
			"A .catch handler that takes no error discards it. Log it, map it, or let it propagate.",
		),
		"no-coverage-exclude": rule(
			"Property[key.name='coverage'] > ObjectExpression > Property[key.name='exclude']",
			"coverage.exclude takes source out of the coverage floor. Test it; if it truly cannot be, disable this line with a reason and log it in docs/ai-review-log.md.",
		),
	},
};
