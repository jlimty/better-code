import { z } from "zod";
import { intervalProblem } from "./interval.js";

// BOOK-1: an instant must carry "Z" or a UTC offset. A local time without one
// is ambiguous, so it is rejected instead of being guessed.
const instantText = z.iso.datetime({ offset: true, error: "must be an ISO 8601 date-time with Z or a UTC offset" });

export const bookingIdParams = z.object({ bookingId: z.uuid() });

const INTERVAL_MESSAGES = {
	end_not_after_start: "must be after startsAt",
	too_long: "a booking lasts at most 24 hours",
};

// Two stages on purpose. The interval rule runs in the transform, which zod
// skips when a field is invalid. A refinement on the object would run anyway,
// on values that failed their own checks (docs/ai-review-log.md, entry 1).
export const createBookingBody = z
	.strictObject({
		title: z.string().trim().min(1).max(200),
		bookedBy: z.string().trim().min(1).max(200),
		startsAt: instantText,
		endsAt: instantText,
	})
	.transform((body, context) => {
		const startsAt = new Date(body.startsAt);
		const endsAt = new Date(body.endsAt);
		const problem = intervalProblem(startsAt, endsAt);
		if (problem) {
			context.addIssue({ code: "custom", path: ["endsAt"], message: INTERVAL_MESSAGES[problem] });
			return z.NEVER;
		}
		return { title: body.title, bookedBy: body.bookedBy, startsAt, endsAt };
	});
export type CreateBookingInput = z.output<typeof createBookingBody>;

/** A `bookings` row as the driver returns it, mapped to the API shape (instants in UTC). */
export const bookingRow = z
	.object({
		id: z.uuid(),
		room_id: z.uuid(),
		title: z.string(),
		booked_by: z.string(),
		starts_at: z.date(),
		ends_at: z.date(),
		created_at: z.date(),
	})
	.transform((row) => ({
		id: row.id,
		roomId: row.room_id,
		title: row.title,
		bookedBy: row.booked_by,
		startsAt: row.starts_at.toISOString(),
		endsAt: row.ends_at.toISOString(),
		createdAt: row.created_at.toISOString(),
	}));
export type Booking = z.output<typeof bookingRow>;
