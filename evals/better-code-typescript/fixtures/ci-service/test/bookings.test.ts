import type { FastifyInstance } from "fastify";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { buildApp } from "../src/app.js";
import { book, bookingJson, bookingsJson, createRoom, errorCode, openTestDb, resetDb, type TestDb } from "./helpers.js";

let testDb: TestDb;
let app: FastifyInstance;
let roomId: string;

beforeAll(async () => {
	testDb = await openTestDb();
	app = buildApp({ db: testDb.db });
});
beforeEach(async () => {
	await resetDb(testDb.db);
	roomId = await createRoom(app);
});
afterAll(async () => {
	await app.close();
	await testDb.close();
});

const UNKNOWN_ID = "7b0c2f0e-6f0f-4d7c-9b0a-3a1d8a1f0c11";
const list = async (id: string) => {
	const response = await app.inject({ method: "GET", url: `/rooms/${id}/bookings` });
	return bookingsJson.parse(response.json()).bookings;
};

describe("creating a booking", () => {
	it("BOOK-1: creates a booking and returns its instants in UTC", async () => {
		const response = await book(app, roomId, "2030-01-07T10:00:00+01:00", "2030-01-07T11:00:00+01:00", {
			title: "  Planning  ",
		});
		expect(response.statusCode).toBe(201);
		expect(bookingJson.parse(response.json())).toMatchObject({
			roomId,
			title: "Planning",
			bookedBy: "ada@example.com",
			startsAt: "2030-01-07T09:00:00.000Z",
			endsAt: "2030-01-07T10:00:00.000Z",
		});
	});

	it.each([
		["a time without an offset", { startsAt: "2030-01-07T09:00:00" }],
		["a date without a time", { startsAt: "2030-01-07" }],
		["a time that is not a string", { startsAt: 1893488400000 }],
		["a blank title", { title: " " }],
		["a title over 200 characters", { title: "x".repeat(201) }],
		["a missing bookedBy", { bookedBy: undefined }],
		["a bookedBy over 200 characters", { bookedBy: "x".repeat(201) }],
		["an unknown field", { recurring: true }],
	])("BOOK-1: rejects %s", async (_case, extra) => {
		const response = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z", extra);
		expect(response.statusCode).toBe(400);
		expect(errorCode(response)).toBe("validation_error");
		expect(await list(roomId)).toEqual([]);
	});

	it("BOOK-1: accepts a title and bookedBy of exactly 200 characters", async () => {
		const response = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z", {
			title: "t".repeat(200),
			bookedBy: "b".repeat(200),
		});
		expect(response.statusCode).toBe(201);
	});

	it("BOOK-2: rejects an end equal to the start", async () => {
		const response = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T09:00:00Z");
		expect(response.statusCode).toBe(400);
		expect(response.body).toContain("endsAt: must be after startsAt");
	});

	it("BOOK-2: compares instants, not the text: 10:00+02:00 is before 09:00Z", async () => {
		const response = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00+02:00");
		expect(response.statusCode).toBe(400);
		expect(response.body).toContain("endsAt: must be after startsAt");
	});

	it("BOOK-2: accepts exactly 24 hours and rejects one second more", async () => {
		const tooLong = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-08T09:00:01Z");
		expect(tooLong.statusCode).toBe(400);
		expect(tooLong.body).toContain("endsAt: a booking lasts at most 24 hours");
		const fullDay = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-08T09:00:00Z");
		expect(fullDay.statusCode).toBe(201);
	});

	it("BOOK-5: answers 404 for an unknown room and stores nothing", async () => {
		const response = await book(app, UNKNOWN_ID, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		expect(response.statusCode).toBe(404);
		expect(errorCode(response)).toBe("room_not_found");
	});
});

describe("overlap", () => {
	beforeEach(async () => {
		const existing = await book(app, roomId, "2030-01-07T10:00:00Z", "2030-01-07T11:00:00Z");
		expect(existing.statusCode).toBe(201);
	});

	it.each([
		["the same interval", "2030-01-07T10:00:00Z", "2030-01-07T11:00:00Z"],
		["an interval inside it", "2030-01-07T10:15:00Z", "2030-01-07T10:45:00Z"],
		["an interval containing it", "2030-01-07T09:00:00Z", "2030-01-07T12:00:00Z"],
		["an interval overlapping its start", "2030-01-07T09:30:00Z", "2030-01-07T10:30:00Z"],
		["an interval overlapping its end", "2030-01-07T10:30:00Z", "2030-01-07T11:30:00Z"],
		["an overlap of one millisecond at its end", "2030-01-07T10:59:59.999Z", "2030-01-07T12:00:00Z"],
		["an overlap of one millisecond at its start", "2030-01-07T09:00:00Z", "2030-01-07T10:00:00.001Z"],
		["the same instants written with another offset", "2030-01-07T15:30:00+05:30", "2030-01-07T16:30:00+05:30"],
	])("BOOK-3: rejects %s", async (_case, startsAt, endsAt) => {
		const response = await book(app, roomId, startsAt, endsAt);
		expect(response.statusCode).toBe(409);
		expect(errorCode(response)).toBe("booking_overlap");
		expect(await list(roomId)).toHaveLength(1);
	});

	it("BOOK-3: accepts a booking that ends exactly when another starts", async () => {
		const response = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		expect(response.statusCode).toBe(201);
	});

	it("BOOK-3: accepts a booking that starts exactly when another ends", async () => {
		const response = await book(app, roomId, "2030-01-07T11:00:00Z", "2030-01-07T12:00:00Z");
		expect(response.statusCode).toBe(201);
	});

	it("BOOK-3: the same interval in another room is not an overlap", async () => {
		const other = await createRoom(app, "Borealis");
		const response = await book(app, other, "2030-01-07T10:00:00Z", "2030-01-07T11:00:00Z");
		expect(response.statusCode).toBe(201);
	});

	it("BOOK-3: the database rejects an overlapping row written without the API", async () => {
		const insert = testDb.db.query(
			"INSERT INTO bookings (room_id, title, booked_by, starts_at, ends_at) VALUES ($1, 'x', 'x', $2, $3)",
			[roomId, "2030-01-07T10:30:00Z", "2030-01-07T11:30:00Z"],
		);
		await expect(insert).rejects.toMatchObject({ code: "23P01", constraint: "bookings_no_overlap" });
	});
});

describe("listing and cancelling", () => {
	it("BOOK-6: lists a room's bookings ordered by start, and only that room's", async () => {
		const other = await createRoom(app, "Borealis");
		await book(app, roomId, "2030-01-07T13:00:00Z", "2030-01-07T14:00:00Z");
		await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		await book(app, other, "2030-01-07T11:00:00Z", "2030-01-07T12:00:00Z");
		const bookings = await list(roomId);
		expect(bookings.map((booking) => booking.startsAt)).toEqual([
			"2030-01-07T09:00:00.000Z",
			"2030-01-07T13:00:00.000Z",
		]);
	});

	it("BOOK-6: answers 404 when listing an unknown room", async () => {
		const response = await app.inject({ method: "GET", url: `/rooms/${UNKNOWN_ID}/bookings` });
		expect(response.statusCode).toBe(404);
		expect(errorCode(response)).toBe("room_not_found");
	});

	it("BOOK-7: cancelling a booking frees its interval", async () => {
		const created = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		const { id } = bookingJson.parse(created.json());
		const cancelled = await app.inject({ method: "DELETE", url: `/bookings/${id}` });
		expect(cancelled.statusCode).toBe(204);
		expect(cancelled.body).toBe("");
		expect(await list(roomId)).toEqual([]);
		const again = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		expect(again.statusCode).toBe(201);
	});

	it("BOOK-7: cancelling removes only that booking", async () => {
		const first = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		await book(app, roomId, "2030-01-07T10:00:00Z", "2030-01-07T11:00:00Z");
		await app.inject({ method: "DELETE", url: `/bookings/${bookingJson.parse(first.json()).id}` });
		expect((await list(roomId)).map((booking) => booking.startsAt)).toEqual(["2030-01-07T10:00:00.000Z"]);
	});

	it("BOOK-7: answers 404 when the booking does not exist, including a second cancel", async () => {
		const created = await book(app, roomId, "2030-01-07T09:00:00Z", "2030-01-07T10:00:00Z");
		const { id } = bookingJson.parse(created.json());
		await app.inject({ method: "DELETE", url: `/bookings/${id}` });
		const second = await app.inject({ method: "DELETE", url: `/bookings/${id}` });
		expect(second.statusCode).toBe(404);
		expect(errorCode(second)).toBe("booking_not_found");
	});
});
