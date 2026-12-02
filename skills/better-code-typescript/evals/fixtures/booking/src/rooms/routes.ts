import type { FastifyInstance } from "fastify";
import type { Db } from "../db.js";
import { ApiError, parseInput } from "../http.js";
import { createRoom, findRoom, listRooms } from "./repository.js";
import { createRoomBody, roomIdParams } from "./schemas.js";

export function registerRoomRoutes(app: FastifyInstance, db: Db): void {
	app.post("/rooms", async (request, reply) => {
		const input = parseInput(createRoomBody, request.body);
		const result = await createRoom(db, input);
		if (result.kind === "name_taken") {
			throw new ApiError(409, "room_name_taken", "a room with this name already exists");
		}
		return reply.code(201).send(result.room);
	});

	app.get("/rooms", async () => ({ rooms: await listRooms(db) }));

	app.get("/rooms/:roomId", async (request) => {
		const { roomId } = parseInput(roomIdParams, request.params);
		const room = await findRoom(db, roomId);
		if (!room) throw new ApiError(404, "room_not_found", "no such room");
		return room;
	});
}
