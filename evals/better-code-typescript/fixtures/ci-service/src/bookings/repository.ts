import { z } from "zod";
import { type Db, EXCLUSION_VIOLATION, isTransient, pgError } from "../db.js";
import { type Booking, bookingRow, type CreateBookingInput } from "./schemas.js";

const COLUMNS = "id, room_id, title, booked_by, starts_at, ends_at, created_at";
const bookingRows = z.array(bookingRow);

/** BOOK-8: how many times one request tries the insert before giving up with a 503. */
export const MAX_ATTEMPTS = 3;

export type CreateBookingResult =
	{ kind: "created"; booking: Booking } | { kind: "room_not_found" } | { kind: "overlap" };

/**
 * BOOK-3/BOOK-4: this function does not check for overlap. The database does:
 * the bookings_no_overlap exclusion constraint (migrations/0001_init.sql)
 * rejects the insert with 23P01, whatever other requests are doing.
 *
 * One statement: the room row is locked first (FOR UPDATE), so writers for one
 * room queue instead of deadlocking inside the constraint check. No room row
 * means no insert (BOOK-5).
 */
export async function createBooking(db: Db, roomId: string, input: CreateBookingInput): Promise<CreateBookingResult> {
	for (let attempt = 1; ; attempt += 1) {
		try {
			const { rows } = await db.query(
				`INSERT INTO bookings (room_id, title, booked_by, starts_at, ends_at)
				 SELECT id, $2, $3, $4, $5 FROM rooms WHERE id = $1 FOR UPDATE
				 RETURNING ${COLUMNS}`,
				[roomId, input.title, input.bookedBy, input.startsAt, input.endsAt],
			);
			const booking = bookingRows.parse(rows)[0];
			return booking ? { kind: "created", booking } : { kind: "room_not_found" };
		} catch (error) {
			if (pgError(error)?.code === EXCLUSION_VIOLATION) return { kind: "overlap" };
			// BOOK-8: a deadlock or serialization failure is retried; the last one
			// propagates and the error handler answers 503, never 500.
			if (isTransient(error) && attempt < MAX_ATTEMPTS) continue;
			throw error;
		}
	}
}

export async function listBookings(db: Db, roomId: string): Promise<Booking[]> {
	const { rows } = await db.query(`SELECT ${COLUMNS} FROM bookings WHERE room_id = $1 ORDER BY starts_at`, [roomId]);
	return bookingRows.parse(rows);
}

/** BOOK-7: true when a booking was deleted, false when there was none. */
export async function cancelBooking(db: Db, bookingId: string): Promise<boolean> {
	const { rows } = await db.query("DELETE FROM bookings WHERE id = $1 RETURNING id", [bookingId]);
	return rows.length > 0;
}
