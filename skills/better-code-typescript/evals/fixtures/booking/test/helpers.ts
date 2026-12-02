import { fileURLToPath } from "node:url";
import type { FastifyInstance } from "fastify";
import pg from "pg";
import { z } from "zod";
import { type Db, migrate, poolDb } from "../src/db.js";

export const MIGRATIONS_DIR = fileURLToPath(new URL("../migrations", import.meta.url));

export interface TestDb {
	db: Db;
	close: () => Promise<void>;
}

/**
 * A migrated PostgreSQL database for tests. It fails, not skips, without
 * DATABASE_URL: the rules under test live in the database, so a stand-in would
 * prove nothing.
 */
export async function openTestDb(maxConnections = 5): Promise<TestDb> {
	const url = process.env["DATABASE_URL"];
	if (!url) throw new Error("tests need DATABASE_URL pointing at a PostgreSQL database (see README, Development)");
	const pool = new pg.Pool({ connectionString: url, max: maxConnections });
	const db = poolDb(pool);
	await migrate(db, MIGRATIONS_DIR);
	return { db, close: () => pool.end() };
}

export async function resetDb(db: Db): Promise<void> {
	await db.query("TRUNCATE bookings, rooms");
}

export const errorJson = z.object({ error: z.object({ code: z.string(), message: z.string() }) });
export const roomJson = z.strictObject({
	id: z.uuid(),
	name: z.string(),
	capacity: z.number(),
	createdAt: z.iso.datetime(),
});
export const bookingJson = z.strictObject({
	id: z.uuid(),
	roomId: z.uuid(),
	title: z.string(),
	bookedBy: z.string(),
	startsAt: z.iso.datetime(),
	endsAt: z.iso.datetime(),
	createdAt: z.iso.datetime(),
});
export const bookingsJson = z.object({ bookings: z.array(bookingJson) });

export async function createRoom(app: FastifyInstance, name = "Atlas"): Promise<string> {
	const response = await app.inject({ method: "POST", url: "/rooms", payload: { name, capacity: 8 } });
	if (response.statusCode !== 201) throw new Error(`creating room failed: ${response.body}`);
	return roomJson.parse(response.json()).id;
}

export function book(app: FastifyInstance, roomId: string, startsAt: string, endsAt: string, extra: object = {}) {
	return app.inject({
		method: "POST",
		url: `/rooms/${roomId}/bookings`,
		payload: { title: "Planning", bookedBy: "ada@example.com", startsAt, endsAt, ...extra },
	});
}

export function errorCode(response: { json: () => unknown }): string {
	return errorJson.parse(response.json()).error.code;
}
