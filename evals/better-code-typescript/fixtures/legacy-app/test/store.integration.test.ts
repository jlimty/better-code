import { afterAll, describe, expect, it } from "vitest";
import { newHold } from "../src/holds.js";
import { pgStore } from "../src/store.js";

const url = process.env.DATABASE_URL;

// Needs a PostgreSQL database with the holds table. Skipped without DATABASE_URL.
describe.skipIf(!url)("pg store", () => {
  const store = pgStore(url ?? "");
  afterAll(() => store.close());

  it("finds a saved hold while it is active", async () => {
    const now = new Date();
    const hold = newHold(`P-${now.getTime()}`, "Ana", 1, now);
    await store.save(hold);
    expect(await store.activeHolds(hold.parcelId, now)).toHaveLength(1);
  });

  it("releases a hold", async () => {
    const now = new Date();
    const hold = newHold(`R-${now.getTime()}`, "Ben", 1, now);
    await store.save(hold);
    expect(await store.release(hold.parcelId, new Date(now.getTime() + 1000))).toBe(1);
  });
});
