import { readdir, readFile } from "node:fs/promises";
import { join } from "node:path";
import type { Pool } from "pg";
import { z } from "zod";

/**
 * The only way the service talks to PostgreSQL. Rows come back as `unknown` on
 * purpose: every caller parses them with a schema (AGENTS.md, "parsed, never asserted").
 */
export interface Db {
	query(text: string, values?: readonly unknown[]): Promise<{ rows: unknown[] }>;
}

export function poolDb(pool: Pool): Db {
	return {
		// Without values pg uses the simple protocol, which migrations need (several statements).
		query: (text, values) => (values === undefined ? pool.query(text) : pool.query(text, [...values])),
	};
}

// PostgreSQL error codes this service handles by name.
export const UNIQUE_VIOLATION = "23505";
export const EXCLUSION_VIOLATION = "23P01";
export const SERIALIZATION_FAILURE = "40001";
export const DEADLOCK_DETECTED = "40P01";

const pgErrorSchema = z.object({ code: z.string(), constraint: z.string().optional() });

/** The SQLSTATE code and constraint of a PostgreSQL error, or undefined for any other error. */
export function pgError(error: unknown): { code: string; constraint?: string | undefined } | undefined {
	const parsed = pgErrorSchema.safeParse(error);
	return parsed.success ? parsed.data : undefined;
}

export function isTransient(error: unknown): boolean {
	const code = pgError(error)?.code;
	return code === SERIALIZATION_FAILURE || code === DEADLOCK_DETECTED;
}

const appliedSchema = z.array(z.object({ name: z.string() }));

/**
 * Applies the .sql files in `dir` that have not been applied yet, in name
 * order, each in its own transaction. Run by one process at a time (the
 * deploy's migrate step); a second concurrent runner fails on the primary key
 * and changes nothing.
 */
export async function migrate(db: Db, dir: string): Promise<string[]> {
	await db.query(
		"CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())",
	);
	const { rows } = await db.query("SELECT name FROM schema_migrations");
	const applied = new Set(appliedSchema.parse(rows).map((row) => row.name));
	const files = (await readdir(dir)).filter((file) => /^\d{4}_[a-z0-9_]+\.sql$/.test(file)).sort();
	const ran: string[] = [];
	for (const file of files) {
		if (applied.has(file)) continue;
		const sql = await readFile(join(dir, file), "utf8");
		// The file name passed the pattern above, so it is safe to inline.
		await db.query(`BEGIN;\n${sql}\nINSERT INTO schema_migrations (name) VALUES ('${file}');\nCOMMIT;`);
		ran.push(file);
	}
	return ran;
}
