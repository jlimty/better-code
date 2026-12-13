import pg from "pg";
import type { Hold } from "./holds.js";

export interface HoldStore {
  activeHolds(parcelId: string, now: Date): Promise<Hold[]>;
  save(hold: Hold): Promise<void>;
  release(parcelId: string, now: Date): Promise<number>;
  close(): Promise<void>;
}

interface Row {
  parcel_id: string;
  customer: string;
  held_from: Date;
  held_until: Date;
}

export function pgStore(databaseUrl: string): HoldStore {
  const pool = new pg.Pool({ connectionString: databaseUrl });
  return {
    async activeHolds(parcelId, now) {
      const result = await pool.query<Row>(
        "select parcel_id, customer, held_from, held_until from holds where parcel_id = $1 and held_from <= $2 and held_until > $2",
        [parcelId, now],
      );
      return result.rows.map((r) => ({
        parcelId: r.parcel_id,
        customer: r.customer,
        from: r.held_from,
        until: r.held_until,
      }));
    },
    async save(hold) {
      await pool.query(
        "insert into holds (parcel_id, customer, held_from, held_until) values ($1, $2, $3, $4)",
        [hold.parcelId, hold.customer, hold.from, hold.until],
      );
    },
    async release(parcelId, now) {
      const result = await pool.query(
        "update holds set held_until = $2 where parcel_id = $1 and held_until > $2",
        [parcelId, now],
      );
      return result.rowCount ?? 0;
    },
    async close() {
      await pool.end();
    },
  };
}
