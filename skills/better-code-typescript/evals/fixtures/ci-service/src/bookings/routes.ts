import type { FastifyInstance } from "fastify";
import type { Db } from "../db.js";
import { ApiError, parseInput } from "../http.js";
import { findRoom } from "../rooms/repository.js";
import { roomIdParams } from "../rooms/schemas.js";
import { cancelBooking, createBooking, listBookings } from "./repository.js";
import { bookingIdParams, createBookingBody } from "./schemas.js";

export function registerBookingRoutes(app: FastifyInstance, db: Db): void {
	app.post("/rooms/:roomId/bookings", async (request, reply) => {
		const { roomId } = parseInput(roomIdParams, request.params);
		const input = parseInput(createBookingBody, request.body);
		const result = await createBooking(db, roomId, input);
		switch (result.kind) {
			case "created":
				return reply.code(201).send(result.booking);
			case "room_not_found":
				throw new ApiError(404, "room_not_found", "no such room");
			case "overlap":
				throw new ApiError(409, "booking_overlap", "the room is already booked during this time");
		}
	});

	app.get("/rooms/:roomId/bookings", async (request) => {
		const { roomId } = parseInput(roomIdParams, request.params);
		if (!(await findRoom(db, roomId))) throw new ApiError(404, "room_not_found", "no such room");
		return { bookings: await listBookings(db, roomId) };
	});

	app.delete("/bookings/:bookingId", async (request, reply) => {
		const { bookingId } = parseInput(bookingIdParams, request.params);
		if (!(await cancelBooking(db, bookingId))) throw new ApiError(404, "booking_not_found", "no such booking");
		return reply.code(204).send();
	});
}
