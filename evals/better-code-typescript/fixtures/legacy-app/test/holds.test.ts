import { describe, expect, it } from "vitest";
import { canHold, HoldError, isActive, newHold } from "../src/holds.js";

const now = new Date("2026-06-01T09:00:00Z");

describe("holds", () => {
  it("holds a parcel for the days asked", () => {
    const hold = newHold("P-1", "Ana", 3, now);
    expect(hold.until.toISOString()).toBe("2026-06-04T09:00:00.000Z");
  });

  it("refuses a hold longer than seven days", () => {
    expect(() => newHold("P-1", "Ana", 8, now)).toThrow(HoldError);
  });

  it("refuses a hold without a customer", () => {
    expect(() => newHold("P-1", " ", 1, now)).toThrow(HoldError);
  });

  it("is active until its end, not at it", () => {
    const hold = newHold("P-1", "Ana", 1, now);
    expect(isActive(hold, new Date("2026-06-02T08:59:59Z"))).toBe(true);
    expect(isActive(hold, new Date("2026-06-02T09:00:00Z"))).toBe(false);
  });

  it("allows one active hold per parcel", () => {
    const existing = [newHold("P-1", "Ana", 2, now)];
    expect(canHold(existing, "P-1", now)).toBe(false);
    expect(canHold(existing, "P-2", now)).toBe(true);
  });
});
