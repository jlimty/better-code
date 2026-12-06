/** BOOK-2: the longest booking allowed. */
export const MAX_BOOKING_MS = 24 * 60 * 60 * 1000;

export type IntervalProblem = "end_not_after_start" | "too_long";

/**
 * BOOK-2: a booking is the half-open interval [startsAt, endsAt). It must be
 * non-empty and at most MAX_BOOKING_MS long. Instants are compared as UTC
 * epoch milliseconds, so the offsets the client wrote do not matter.
 */
export function intervalProblem(startsAt: Date, endsAt: Date): IntervalProblem | undefined {
	const durationMs = endsAt.getTime() - startsAt.getTime();
	if (durationMs <= 0) return "end_not_after_start";
	if (durationMs > MAX_BOOKING_MS) return "too_long";
	return undefined;
}
