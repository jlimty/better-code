import { describe, expect, it } from "vitest";
import { loadConfig } from "../src/config.js";

const DATABASE_URL = "postgres://app:test-only-not-a-secret@localhost:5432/rooms";

describe("configuration", () => {
	it("CONF-1: refuses to start without DATABASE_URL", () => {
		expect(() => loadConfig({})).toThrow(/DATABASE_URL/);
	});

	it("CONF-1: refuses an empty DATABASE_URL, as .env.example ships it", () => {
		expect(() => loadConfig({ DATABASE_URL: "" })).toThrow(/DATABASE_URL is required/);
	});

	it("CONF-1: refuses a DATABASE_URL that is not a postgres URL", () => {
		expect(() => loadConfig({ DATABASE_URL: "mysql://localhost/rooms" })).toThrow(/postgres:\/\//);
	});

	it("CONF-2: never includes a rejected value in the error", () => {
		const secret = "hunter2-test-only-not-a-secret";
		let message = "";
		try {
			loadConfig({ DATABASE_URL: secret, PORT: "0" });
		} catch (error) {
			message = String(error);
		}
		expect(message).toContain("DATABASE_URL");
		expect(message).toContain("PORT");
		expect(message).not.toContain(secret);
	});

	it("CONF-3: applies defaults for PORT, HOST and LOG_LEVEL", () => {
		expect(loadConfig({ DATABASE_URL })).toEqual({
			databaseUrl: DATABASE_URL,
			port: 3000,
			host: "0.0.0.0",
			logLevel: "info",
		});
	});

	it("CONF-3: reads PORT as a number and rejects one out of range", () => {
		expect(loadConfig({ DATABASE_URL, PORT: "8080" }).port).toBe(8080);
		expect(() => loadConfig({ DATABASE_URL, PORT: "70000" })).toThrow(/PORT/);
	});
});
