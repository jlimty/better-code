import { z } from "zod";

// CONF-1: environment variables are parsed, never assumed. There is no default
// DATABASE_URL: the service does not start without a real one.
const configSchema = z.object({
	DATABASE_URL: z
		.string()
		.min(1, "is required")
		.refine((value) => /^postgres(ql)?:\/\/.+/.test(value), "must be a postgres:// connection string"),
	PORT: z.coerce.number().int().min(1).max(65535).default(3000),
	HOST: z.string().min(1).default("0.0.0.0"),
	LOG_LEVEL: z.enum(["fatal", "error", "warn", "info", "debug", "trace", "silent"]).default("info"),
});

export interface Config {
	databaseUrl: string;
	port: number;
	host: string;
	logLevel: string;
}

export function loadConfig(env: Record<string, string | undefined>): Config {
	const parsed = configSchema.safeParse(env);
	if (!parsed.success) {
		// Names and reasons only: a rejected value may be a secret, so it is never printed.
		const problems = parsed.error.issues.map((issue) => `${issue.path.join(".")} ${issue.message}`);
		throw new Error(`invalid configuration: ${problems.join("; ")}`);
	}
	return {
		databaseUrl: parsed.data.DATABASE_URL,
		port: parsed.data.PORT,
		host: parsed.data.HOST,
		logLevel: parsed.data.LOG_LEVEL,
	};
}
