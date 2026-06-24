/** ~1.1 m precision — stable keys for duplicate detection and lookup cache. */
export const COORD_KEY_DECIMALS = 5;

export function coordKeys(lat: number, lon: number): { latKey: number; lonKey: number } {
  const f = 10 ** COORD_KEY_DECIMALS;
  return {
    latKey: Math.round(lat * f) / f,
    lonKey: Math.round(lon * f) / f,
  };
}
