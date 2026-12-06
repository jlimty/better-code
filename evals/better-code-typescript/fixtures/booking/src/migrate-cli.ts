import { fileURLToPath } from "node:url";
import pg from "pg";
import { loadConfig } from "./config.js";
import { migrate, poolDb } from "./db.js";

// Applies pending migrations and exits. Run once per deploy, before the new version starts.
const config = loadConfig(process.env);
const pool = new pg.Pool({ connectionString: config.databaseUrl, max: 1 });
try {
	const ran = await migrate(poolDb(pool), fileURLToPath(new URL("../migrations", import.meta.url)));
	console.log(ran.length === 0 ? "migrate: nothing to apply" : `migrate: applied ${ran.join(", ")}`);
} finally {
	await pool.end();
}
