import type { FastifyInstance } from "fastify";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { z } from "zod";
import { buildApp } from "../src/app.js";
import { createRoom, errorCode, openTestDb, resetDb, roomJson, type TestDb } from "./helpers.js";

let testDb: TestDb;
let app: FastifyInstance;

beforeAll(async () => {
	testDb = await openTestDb();
	app = buildApp({ db: testDb.db });
});
beforeEach(() => resetDb(testDb.db));
afterAll(async () => {
	await app.close();
	await testDb.close();
});

const post = (payload: unknown) => app.inject({ method: "POST", url: "/rooms", payload: payload as object });

describe("rooms", () => {
	it("ROOM-1: creates a room and returns it with an id", async () => {
		const response = await post({ name: "  Atlas  ", capacity: 8 });
		expect(response.statusCode).toBe(201);
		const room = roomJson.parse(response.json());
		expect(room).toMatchObject({ name: "Atlas", capacity: 8 });
	});

	it.each([
		["a missing name", { capacity: 4 }],
		["a blank name", { name: "   ", capacity: 4 }],
		["a name over 100 characters", { name: "x".repeat(101), capacity: 4 }],
		["a capacity of zero", { name: "Atlas", capacity: 0 }],
		["a fractional capacity", { name: "Atlas", capacity: 2.5 }],
		["a capacity sent as a string", { name: "Atlas", capacity: "4" }],
		["an unknown field", { name: "Atlas", capacity: 4, floor: 3 }],
	])("ROOM-1: rejects %s", async (_case, payload) => {
		const response = await post(payload);
		expect(response.statusCode).toBe(400);
		expect(errorCode(response)).toBe("validation_error");
	});

	it("ROOM-2: rejects a second room with the same name", async () => {
		await createRoom(app, "Atlas");
		const response = await post({ name: "Atlas", capacity: 2 });
		expect(response.statusCode).toBe(409);
		expect(errorCode(response)).toBe("room_name_taken");
	});

	it("ROOM-3: lists rooms ordered by name", async () => {
		await createRoom(app, "Zephyr");
		await createRoom(app, "Atlas");
		const response = await app.inject({ method: "GET", url: "/rooms" });
		expect(response.statusCode).toBe(200);
		const { rooms } = z.object({ rooms: z.array(roomJson) }).parse(response.json());
		expect(rooms.map((room) => room.name)).toEqual(["Atlas", "Zephyr"]);
	});

	it("ROOM-4: returns one room by id", async () => {
		const id = await createRoom(app, "Atlas");
		const response = await app.inject({ method: "GET", url: `/rooms/${id}` });
		expect(response.statusCode).toBe(200);
		expect(roomJson.parse(response.json())).toMatchObject({ id, name: "Atlas", capacity: 8 });
	});

	it("ROOM-4: answers 404 for an unknown room", async () => {
		const response = await app.inject({ method: "GET", url: "/rooms/7b0c2f0e-6f0f-4d7c-9b0a-3a1d8a1f0c11" });
		expect(response.statusCode).toBe(404);
		expect(errorCode(response)).toBe("room_not_found");
	});

	it("API-1: answers 400 for an id that is not a UUID", async () => {
		const response = await app.inject({ method: "GET", url: "/rooms/42" });
		expect(response.statusCode).toBe(400);
		expect(errorCode(response)).toBe("validation_error");
	});
});

describe("API conventions", () => {
	it("API-1: answers 400 for malformed JSON", async () => {
		const response = await app.inject({
			method: "POST",
			url: "/rooms",
			headers: { "content-type": "application/json" },
			payload: "{not json",
		});
		expect(response.statusCode).toBe(400);
		expect(errorCode(response)).toBe("bad_request");
	});

	it("API-1: answers 404 with the error shape for an unknown route", async () => {
		const response = await app.inject({ method: "GET", url: "/nope" });
		expect(response.statusCode).toBe(404);
		expect(errorCode(response)).toBe("not_found");
	});

	it("API-3: /healthz answers 200 when the database answers", async () => {
		const response = await app.inject({ method: "GET", url: "/healthz" });
		expect(response.statusCode).toBe(200);
		expect(response.json()).toEqual({ status: "ok" });
	});
});
