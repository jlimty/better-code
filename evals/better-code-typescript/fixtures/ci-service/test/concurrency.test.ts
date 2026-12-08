// BOOK-4: the overlap rule holds when requests arrive at the same time.
// `npm run test:race` runs this file 20 times. It needs the real engine: every
// request must be able to hold its own connection and truly race the others.
import type { FastifyInstance } from "fastify";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { z } from "zod";
import { buildApp } from "../src/app.js";
import { book, bookingJson, createRoom, openTestDb, resetDb, type TestDb } from "./helpers.js";

const CONNECTIONS = 20;
let testDb: TestDb;
let app: FastifyInstance;

// The check sits here, not at the top of the file: `vitest list` (the rules gate)
// loads this file without a database, and a top-level throw would fail it.
beforeAll(async () => {
	if (!process.env["DATABASE_URL"]) {
		throw new Error("concurrency tests need DATABASE_URL: an in-process stand-in cannot race");
	}
	testDb = await openTestDb(CONNECTIONS);
	app = buildApp({ db: testDb.db });
});
beforeEach(() => resetDb(testDb.db));
afterAll(async () => {
	await app.close();
	await testDb.close();
});

const at = (minutes: number) => new Date(Date.UTC(2030, 0, 7, 9, 0) + minutes * 60_000).toISOString();
const statuses = (responses: { statusCode: number }[]) => responses.map((response) => response.statusCode).sort();

/** Asks the database, not the API, whether any two bookings of one room overlap. */
async function overlappingPairs(): Promise<number> {
	const { rows } = await testDb.db.query(
		`SELECT count(*)::int AS pairs FROM bookings a JOIN bookings b
		 ON a.room_id = b.room_id AND a.id < b.id AND a.starts_at < b.ends_at AND b.starts_at < a.ends_at`,
	);
	return (
		z
			.array(z.object({ pairs: z.number() }))
			.length(1)
			.parse(rows)[0]?.pairs ?? -1
	);
}

describe("simultaneous bookings", () => {
	it("BOOK-4: the test database really runs requests on separate connections", async () => {
		const pids = await Promise.all(
			Array.from({ length: CONNECTIONS }, () => testDb.db.query("SELECT pg_backend_pid() AS pid, pg_sleep(0.05)")),
		);
		const distinct = new Set(pids.map((result) => z.object({ pid: z.number() }).parse(result.rows[0]).pid));
		expect(distinct.size).toBe(CONNECTIONS);
	});

	it("BOOK-4: of 40 simultaneous requests for the same interval, exactly one wins", async () => {
		const roomId = await createRoom(app);
		const responses = await Promise.all(Array.from({ length: 40 }, () => book(app, roomId, at(0), at(60))));
		expect(statuses(responses)).toEqual([201, ...Array.from({ length: 39 }, () => 409)]);
		expect(await overlappingPairs()).toBe(0);
	});

	it("BOOK-4: simultaneous staggered intervals never leave two overlapping bookings", async () => {
		const roomId = await createRoom(app);
		// 40 one-hour requests starting 15 minutes apart: each overlaps its neighbours.
		const responses = await Promise.all(
			Array.from({ length: 40 }, (_, index) => book(app, roomId, at(index * 15), at(index * 15 + 60))),
		);
		const created = responses.filter((response) => response.statusCode === 201);
		const rejected = responses.filter((response) => response.statusCode === 409);
		expect(created.length + rejected.length).toBe(40); // BOOK-8: no 5xx under contention
		expect(created.length).toBeGreaterThanOrEqual(1);
		expect(await overlappingPairs()).toBe(0);
		const bookings = created.map((response) => bookingJson.parse(response.json()));
		const { rows } = await testDb.db.query("SELECT id FROM bookings");
		expect(rows).toHaveLength(bookings.length);
	});

	it("BOOK-4: simultaneous back-to-back bookings all succeed", async () => {
		const roomId = await createRoom(app);
		const responses = await Promise.all(
			Array.from({ length: 20 }, (_, index) => book(app, roomId, at(index * 30), at(index * 30 + 30))),
		);
		expect(statuses(responses)).toEqual(Array.from({ length: 20 }, () => 201));
	});

	it("BOOK-4: simultaneous bookings of the same interval in different rooms all succeed", async () => {
		const roomIds = await Promise.all(
			Array.from({ length: 10 }, (_, index) => createRoom(app, `Room ${String(index)}`)),
		);
		const responses = await Promise.all(roomIds.map((roomId) => book(app, roomId, at(0), at(60))));
		expect(statuses(responses)).toEqual(Array.from({ length: 10 }, () => 201));
	});

	it("ROOM-2: of 20 simultaneous rooms with the same name, exactly one wins", async () => {
		const responses = await Promise.all(
			Array.from({ length: 20 }, () =>
				app.inject({ method: "POST", url: "/rooms", payload: { name: "Atlas", capacity: 4 } }),
			),
		);
		expect(statuses(responses)).toEqual([201, ...Array.from({ length: 19 }, () => 409)]);
	});
});
