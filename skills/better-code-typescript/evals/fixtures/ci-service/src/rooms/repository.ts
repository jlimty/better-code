import { z } from "zod";
import { type Db, pgError, UNIQUE_VIOLATION } from "../db.js";
import { type CreateRoomInput, type Room, roomRow } from "./schemas.js";

const COLUMNS = "id, name, capacity, created_at";
const roomRows = z.array(roomRow);

export type CreateRoomResult = { kind: "created"; room: Room } | { kind: "name_taken" };

export async function createRoom(db: Db, input: CreateRoomInput): Promise<CreateRoomResult> {
	try {
		const { rows } = await db.query(`INSERT INTO rooms (name, capacity) VALUES ($1, $2) RETURNING ${COLUMNS}`, [
			input.name,
			input.capacity,
		]);
		return { kind: "created", room: roomRow.parse(rows[0]) };
	} catch (error) {
		// ROOM-2: the unique index decides, so two simultaneous creates cannot both win.
		if (pgError(error)?.code === UNIQUE_VIOLATION) return { kind: "name_taken" };
		throw error;
	}
}

export async function listRooms(db: Db): Promise<Room[]> {
	const { rows } = await db.query(`SELECT ${COLUMNS} FROM rooms ORDER BY name`);
	return roomRows.parse(rows);
}

export async function findRoom(db: Db, roomId: string): Promise<Room | undefined> {
	const { rows } = await db.query(`SELECT ${COLUMNS} FROM rooms WHERE id = $1`, [roomId]);
	return roomRows.parse(rows)[0];
}
