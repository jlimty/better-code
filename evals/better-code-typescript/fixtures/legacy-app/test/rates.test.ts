import { describe, expect, it } from "vitest";
import { quote } from "../src/rates.js";

describe("quote", () => {
  it("prices a light local parcel at the first band", () => {
    expect(quote(500, "local")).toBe(350);
  });

  it("moves to the next band one gram over", () => {
    expect(quote(501, "local")).toBe(550);
  });

  it("adds the national surcharge", () => {
    expect(quote(2_000, "national")).toBe(660);
  });

  it("rounds a remote price up to a whole cent", () => {
    expect(quote(100, "remote")).toBe(543);
  });

  it("rejects a parcel over 30 kg", () => {
    expect(() => quote(30_001, "local")).toThrow(RangeError);
  });

  it("rejects a weight that is not positive", () => {
    expect(() => quote(0, "local")).toThrow(RangeError);
  });
});
