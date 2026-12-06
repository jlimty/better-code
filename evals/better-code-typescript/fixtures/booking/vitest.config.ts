import { configDefaults, defineConfig } from "vitest/config";

export default defineConfig({
	test: {
		// A crashed Stryker run leaves copies of the tests here.
		exclude: [...configDefaults.exclude, ".stryker-tmp/**"],
		// Test files share one PostgreSQL database and truncate it between tests.
		fileParallelism: false,
		coverage: {
			provider: "v8",
			include: ["src/**/*.ts"],
			// Process entry points: wiring only, exercised by the container, not by tests.
			exclude: ["src/server.ts", "src/migrate-cli.ts"],
			thresholds: { lines: 90, branches: 85 }, // the total, over the whole suite
		},
	},
});
