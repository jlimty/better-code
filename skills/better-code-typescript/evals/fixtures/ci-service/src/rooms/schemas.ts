import { z } from "zod";

export const roomIdParams = z.object({ roomId: z.uuid() });

export const createRoomBody = z.strictObject({
	name: z.string().trim().min(1).max(100),
	capacity: z.number().int().min(1).max(10_000),
});
export type CreateRoomInput = z.output<typeof createRoomBody>;

/** A `rooms` row as the driver returns it, mapped to the API shape. */
export const roomRow = z
	.object({ id: z.uuid(), name: z.string(), capacity: z.number().int(), created_at: z.date() })
	.transform((row) => ({
		id: row.id,
		name: row.name,
		capacity: row.capacity,
		createdAt: row.created_at.toISOString(),
	}));
export type Room = z.output<typeof roomRow>;
