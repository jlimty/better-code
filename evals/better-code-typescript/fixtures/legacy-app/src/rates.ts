export type Zone = "local" | "national" | "remote";

export const MAX_WEIGHT_GRAMS = 30_000;

const BANDS: ReadonlyArray<{ upTo: number; cents: number }> = [
  { upTo: 500, cents: 350 },
  { upTo: 2_000, cents: 550 },
  { upTo: 10_000, cents: 1_200 },
  { upTo: MAX_WEIGHT_GRAMS, cents: 2_400 },
];

const SURCHARGE_PERCENT: Record<Zone, number> = { local: 0, national: 20, remote: 55 };

export function isZone(value: string): value is Zone {
  return value === "local" || value === "national" || value === "remote";
}

/** The price in whole cents for a parcel of this weight sent to this zone. */
export function quote(weightGrams: number, zone: Zone): number {
  if (!Number.isInteger(weightGrams) || weightGrams <= 0) {
    throw new RangeError("weight must be a positive whole number of grams");
  }
  if (weightGrams > MAX_WEIGHT_GRAMS) {
    throw new RangeError("parcels over 30 kg are not accepted");
  }
  const band = BANDS.find((b) => weightGrams <= b.upTo);
  if (!band) throw new RangeError("no price band for this weight");
  return Math.ceil((band.cents * (100 + SURCHARGE_PERCENT[zone])) / 100);
}
