import pg from "pg";
import { buildApp } from "./app.js";
import { loadConfig } from "./config.js";
import { poolDb } from "./db.js";

const config = loadConfig(process.env);
const pool = new pg.Pool({ connectionString: config.databaseUrl, max: 10 });
const app = buildApp({ db: poolDb(pool), logLevel: config.logLevel });

// An idle connection that breaks must not crash the process; pg replaces it.
pool.on("error", (error) => {
	app.log.error({ err: error }, "idle database connection failed");
});

async function shutdown(signal: string): Promise<void> {
	app.log.info({ signal }, "shutting down");
	await app.close();
	await pool.end();
}

for (const signal of ["SIGTERM", "SIGINT"] as const) {
	process.once(signal, () => {
		shutdown(signal).catch((error: unknown) => {
			app.log.error({ err: error }, "shutdown failed");
			process.exitCode = 1;
		});
	});
}

await app.listen({ port: config.port, host: config.host });
