/**
 * US EPA PM2.5 → AQI conversion + simple health recommendation.
 * Breakpoints are the 24-hour PM2.5 table (µg/m³).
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

export function pm25ToUsAqi(pm25: number): number {
  if (pm25 == null || Number.isNaN(pm25) || pm25 < 0) return 0;
  const c = Math.round(pm25 * 10) / 10;
  for (const bp of PM25_BREAKPOINTS) {
    if (c >= bp.cLow && c <= bp.cHigh) {
      return Math.round(
        ((bp.aHigh - bp.aLow) / (bp.cHigh - bp.cLow)) * (c - bp.cLow) + bp.aLow,
      );
    }
  }
  return 500;
}

export function aqiLevel(aqi: number): string {
  if (aqi <= 50) return 'Good';
  if (aqi <= 100) return 'Moderate';
  if (aqi <= 150) return 'Unhealthy for Sensitive Groups';
  if (aqi <= 200) return 'Unhealthy';
  if (aqi <= 300) return 'Very Unhealthy';
  return 'Hazardous';
}

export function recommendationForAqi(aqi: number): string {
  if (aqi <= 50)
    return 'Air quality is good — a great time for outdoor activities.';
  if (aqi <= 100)
    return 'Air quality is acceptable; unusually sensitive people should take it easy outdoors.';
  if (aqi <= 150)
    return 'Sensitive groups should limit prolonged outdoor exertion.';
  if (aqi <= 200)
    return 'Reduce prolonged or heavy outdoor exertion; consider a mask outdoors.';
  if (aqi <= 300)
    return 'Avoid outdoor exertion; keep windows closed and use air purification if available.';
  return 'Hazardous air — stay indoors and avoid all outdoor activity.';
}
