export const MAX_HOLD_DAYS = 7;
const DAY_MS = 24 * 60 * 60 * 1000;

export interface Hold {
  parcelId: string;
  customer: string;
  from: Date;
  until: Date;
}

export class HoldError extends Error {}

/** Builds a hold that starts now. The desk keeps a parcel for at most seven days. */
export function newHold(parcelId: string, customer: string, days: number, now: Date): Hold {
  if (parcelId.trim() === "") throw new HoldError("a hold needs a parcel id");
  if (customer.trim() === "") throw new HoldError("a hold needs a customer name");
  if (!Number.isInteger(days) || days < 1 || days > MAX_HOLD_DAYS) {
    throw new HoldError(`a hold lasts between 1 and ${MAX_HOLD_DAYS} days`);
  }
  return { parcelId, customer, from: now, until: new Date(now.getTime() + days * DAY_MS) };
}

export function isActive(hold: Hold, now: Date): boolean {
  return hold.from.getTime() <= now.getTime() && now.getTime() < hold.until.getTime();
}

/** A parcel can have one active hold at a time. */
export function canHold(existing: readonly Hold[], parcelId: string, now: Date): boolean {
  return !existing.some((h) => h.parcelId === parcelId && isActive(h, now));
}
