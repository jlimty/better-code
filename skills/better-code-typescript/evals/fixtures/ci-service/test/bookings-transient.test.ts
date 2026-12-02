// BOOK-8 and API-2/API-3 failure paths. These need the database to fail in a
// chosen way, so they use a scripted Db. They prove error mapping only; the
// overlap rule itself is tested against PostgreSQL in the other files.
import { describe, expect, it } from "vitest";
import { buildApp } from "../src/app.js";
import { createBooking, MAX_ATTEMPTS } from "../src/bookings/repository.js";
import type { Db } from "../src/db.js";
import { book, bookingJson, errorCode } from "./helpers.js";

const ROOM_ID = "7b0c2f0e-6f0f-4d7c-9b0a-3a1d8a1f0c11";
const ROW = {
	id: "0d6f1a52-3c64-4f0e-8a51-2f6a3c1b9e77",
	room_id: ROOM_ID,
	title: "Planning",
	booked_by: "ada@example.com",
	starts_at: new Date("2030-01-07T09:00:00Z"),
	ends_at: new Date("2030-01-07T10:00:00Z"),
	created_at: new Date("2030-01-01T00:00:00Z"),
};
const pgFailure = (code: string) => Object.assign(new Error(`postgres error ${code}`), { code });

/** A Db that answers each query with the next scripted outcome and counts the calls. */
function scriptedDb(outcomes: (Error | unknown[])[]): Db & { calls: number } {
	const scripted = {
		calls: 0,
		query: () => {
			const outcome = outcomes[scripted.calls];
			scripted.calls += 1;
			if (outcome === undefined) return Promise.reject(new Error("scriptedDb: no outcome left"));
			return outcome instanceof Error ? Promise.reject(outcome) : Promise.resolve({ rows: outcome });
		},
	};
	return scripted;
}

const input = { title: "Planning", bookedBy: "ada@example.com", startsAt: ROW.starts_at, endsAt: ROW.ends_at };
const post = (db: Db) => book(buildApp({ db }), ROOM_ID, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");

describe("transient database errors", () => {
	it.each(["40P01", "40001"])("BOOK-8: retries after %s and then succeeds", async (code) => {
		const db = scriptedDb([pgFailure(code), pgFailure(code), [ROW]]);
		const response = await post(db);
		expect(response.statusCode).toBe(201);
		expect(bookingJson.parse(response.json()).id).toBe(ROW.id);
		expect(db.calls).toBe(3);
	});

	it.each(["40P01", "40001"])("BOOK-8: answers 503 with Retry-After, not 500, when %s persists", async (code) => {
		const db = scriptedDb(Array.from({ length: MAX_ATTEMPTS + 2 }, () => pgFailure(code)));
		const response = await post(db);
		expect(response.statusCode).toBe(503);
		expect(response.headers["retry-after"]).toBe("1");
		expect(errorCode(response)).toBe("try_again");
		expect(db.calls).toBe(MAX_ATTEMPTS);
	});

	it("BOOK-8: MAX_ATTEMPTS is 3", () => {
		expect(MAX_ATTEMPTS).toBe(3);
	});

	it("BOOK-8: an overlap is final and is not retried", async () => {
		const db = scriptedDb([pgFailure("23P01"), [ROW]]);
		await expect(createBooking(db, ROOM_ID, input)).resolves.toEqual({ kind: "overlap" });
		expect(db.calls).toBe(1);
	});

	it("BOOK-8: an overlap found on a retry is still a 409", async () => {
		const db = scriptedDb([pgFailure("40P01"), pgFailure("23P01")]);
		const response = await post(db);
		expect(response.statusCode).toBe(409);
		expect(errorCode(response)).toBe("booking_overlap");
	});
});

describe("unexpected errors", () => {
	it("API-2: answers 500 without leaking the cause, and does not retry", async () => {
		const db = scriptedDb([new Error("connection refused: 10.0.0.5"), [ROW]]);
		const response = await post(db);
		expect(response.statusCode).toBe(500);
		expect(response.json()).toEqual({ error: { code: "internal_error", message: "internal error" } });
		expect(db.calls).toBe(1);
	});

	it("API-2: a non-transient database error is a 500 and is not retried", async () => {
		const db = scriptedDb([pgFailure("42P01"), [ROW]]);
		const response = await post(db);
		expect(response.statusCode).toBe(500);
		expect(db.calls).toBe(1);
	});

	it("API-2: an unexpected database error while creating a room is a 500, not a 409", async () => {
		const app = buildApp({ db: scriptedDb([pgFailure("42P01")]) });
		const response = await app.inject({ method: "POST", url: "/rooms", payload: { name: "Atlas", capacity: 4 } });
		expect(response.statusCode).toBe(500);
		expect(errorCode(response)).toBe("internal_error");
	});

	it("API-3: /healthz answers 503 when the database does not answer", async () => {
		const app = buildApp({ db: scriptedDb([new Error("connection refused")]) });
		const response = await app.inject({ method: "GET", url: "/healthz" });
		expect(response.statusCode).toBe(503);
		expect(response.json()).toEqual({ status: "unavailable" });
	});
});
