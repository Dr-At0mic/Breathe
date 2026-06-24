/**
 * US EPA PM2.5 → AQI conversion + a short recommendation string.
 * Used to turn the model's predicted PM2.5 (µg/m³) into the headline AQI the
 * `/air-quality/predicted` endpoint exposes.
 */

const PM25_BREAKPOINTS: Array<{
  cLow: number;
  cHigh: number;
  aLow: number;
  aHigh: number;
}> = [
  { cLow: 0.0, cHigh: 12.0, aLow: 0, aHigh: 50 },
  { cLow: 12.1, cHigh: 35.4, aLow: 51, aHigh: 100 },
  { cLow: 35.5, cHigh: 55.4, aLow: 101, aHigh: 150 },
  { cLow: 55.5, cHigh: 150.4, aLow: 151, aHigh: 200 },
  { cLow: 150.5, cHigh: 250.4, aLow: 201, aHigh: 300 },
  { cLow: 250.5, cHigh: 350.4, aLow: 301, aHigh: 400 },
  { cLow: 350.5, cHigh: 500.4, aLow: 401, aHigh: 500 },
];

/** Convert a PM2.5 concentration (µg/m³) to a US EPA AQI value (0–500). */
export function pm25ToUsAqi(pm25: number): number {
  if (!Number.isFinite(pm25) || pm25 <= 0) return 0;
  const c = Math.round(pm25 * 10) / 10;
  for (const bp of PM25_BREAKPOINTS) {
    if (c >= bp.cLow && c <= bp.cHigh) {
      const aqi =
        ((bp.aHigh - bp.aLow) / (bp.cHigh - bp.cLow)) * (c - bp.cLow) + bp.aLow;
      return Math.round(aqi);
    }
  }
  return 500; // beyond the highest breakpoint
}

/** A short outdoor-activity recommendation keyed off the AQI band. */
export function recommendationForAqi(aqi: number): string {
  if (aqi <= 50) return 'Air quality is good — great time for outdoor activities.';
  if (aqi <= 100) return 'Air quality is acceptable for most people.';
  if (aqi <= 150)
    return 'Sensitive groups should limit prolonged outdoor exertion.';
  if (aqi <= 200)
    return 'Reduce prolonged outdoor activity; sensitive groups stay indoors.';
  if (aqi <= 300) return 'Avoid outdoor exertion — air quality is unhealthy.';
  return 'Hazardous air — stay indoors and use air filtration if available.';
}
