import { describe, expect, it } from "vitest";
import { intervalProblem, MAX_BOOKING_MS } from "../src/bookings/interval.js";

const start = new Date("2030-01-07T09:00:00Z");
const after = (ms: number) => new Date(start.getTime() + ms);

describe("booking interval", () => {
	it("BOOK-2: the maximum length is 24 hours", () => {
		expect(MAX_BOOKING_MS).toBe(86_400_000);
	});

	it("BOOK-2: accepts the shortest interval, one millisecond", () => {
		expect(intervalProblem(start, after(1))).toBeUndefined();
	});

	it("BOOK-2: rejects an empty interval", () => {
		expect(intervalProblem(start, start)).toBe("end_not_after_start");
	});

	it("BOOK-2: rejects an end before the start", () => {
		expect(intervalProblem(start, after(-1))).toBe("end_not_after_start");
	});

	it("BOOK-2: accepts exactly 24 hours", () => {
		expect(intervalProblem(start, after(MAX_BOOKING_MS))).toBeUndefined();
	});

	it("BOOK-2: rejects one millisecond over 24 hours", () => {
		expect(intervalProblem(start, after(MAX_BOOKING_MS + 1))).toBe("too_long");
	});
});
