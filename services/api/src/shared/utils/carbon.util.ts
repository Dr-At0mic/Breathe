import { Trip, TransportMode } from '../entities/trip.entity';

/** kg CO2 per passenger-km (simplified lifecycle averages). */
const EMISSION_KG_PER_KM: Record<TransportMode, number> = {
  car: 0.192,
  train: 0.041,
  rail: 0.041,
  plane: 0.255,
  air: 0.255,
  sea: 0.019,
};

const BASELINE_MODE: TransportMode = 'car';
const DEFAULT_TRIP_KM = 42.5;

export type CarbonTripRow = {
  tripName: string;
  destination: string;
  transportMode: TransportMode;
  distanceKm: number;
  emissionsKg: number;
  avoidedKg: number;
  completedAt?: string;
};

export type CarbonSummary = {
  co2AvoidedKg: number;
  totalDistanceKm: number;
  tripCount: number;
  trips: CarbonTripRow[];
};

function haversineKm(
  lat1: number,
  lon1: number,
  lat2: number,
  lon2: number,
): number {
  const toRad = (d: number) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return 6371 * c;
}

export function estimateTripDistanceKm(
  trip: Trip,
  destLat?: number,
  destLon?: number,
): number {
  if (
    trip.originLat != null &&
    trip.originLon != null &&
    destLat != null &&
    destLon != null
  ) {
    return Math.max(5, haversineKm(trip.originLat, trip.originLon, destLat, destLon) * 1.15);
  }
  return DEFAULT_TRIP_KM;
}

export function summarizeCarbon(
  rows: Array<{
    trip: Trip;
    distanceKm: number;
  }>,
): CarbonSummary {
  const trips: CarbonTripRow[] = rows.map(({ trip, distanceKm }) => {
    const mode = (trip.transportMode || 'plane') as TransportMode;
    const factor = EMISSION_KG_PER_KM[mode] ?? EMISSION_KG_PER_KM.plane;
    const baseline = EMISSION_KG_PER_KM[BASELINE_MODE];
    const emissionsKg = distanceKm * factor;
    const avoidedKg = Math.max(0, distanceKm * (baseline - factor));
    return {
      tripName: trip.tripName,
      destination: trip.destination,
      transportMode: mode,
      distanceKm: Math.round(distanceKm * 10) / 10,
      emissionsKg: Math.round(emissionsKg * 10) / 10,
      avoidedKg: Math.round(avoidedKg * 10) / 10,
      completedAt: trip.completedAt?.toISOString().slice(0, 10),
    };
  });

  const co2AvoidedKg = Math.round(
    trips.reduce((s, t) => s + t.avoidedKg, 0),
  );
  const totalDistanceKm = Math.round(
    trips.reduce((s, t) => s + t.distanceKm, 0),
  );

  return {
    co2AvoidedKg,
    totalDistanceKm,
    tripCount: trips.length,
    trips,
  };
}

function escapePdfText(text: string): string {
  return text.replace(/\\/g, '\\\\').replace(/\(/g, '\\(').replace(/\)/g, '\\)');
}

/** Minimal valid PDF 1.4 with Helvetica text lines (no external dependency). */
export function buildCarbonReportPdf(opts: {
  userLabel: string;
  generatedAt: string;
  summary: CarbonSummary;
}): Buffer {
  const lines = [
    'Breathe — Carbon Impact Report',
    `Prepared for: ${opts.userLabel}`,
    `Generated: ${opts.generatedAt}`,
    '',
    `Completed trips: ${opts.summary.tripCount}`,
    `Total distance: ${opts.summary.totalDistanceKm} km`,
    `Estimated CO2 avoided vs car baseline: ${opts.summary.co2AvoidedKg} kg`,
    '',
    'Trip breakdown:',
    ...opts.summary.trips.map(
      (t) =>
        `- ${t.tripName} (${t.destination}): ${t.distanceKm} km, mode ${t.transportMode}, avoided ${t.avoidedKg} kg`,
    ),
    '',
    'Methodology: per-passenger emission factors vs private-car baseline.',
    'Distances use origin/destination coordinates when available.',
  ];

  const fontObj = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';
  const contentParts: string[] = ['BT /F1 11 Tf'];
  let y = 750;
  for (const line of lines) {
    contentParts.push(`72 ${y} Td (${escapePdfText(line)}) Tj`);
    y -= 16;
    if (y < 72) break;
  }
  contentParts.push('ET');
  const stream = contentParts.join('\n');
  const streamLen = Buffer.byteLength(stream, 'utf8');

  const objects = [
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n',
    `4 0 obj\n<< /Length ${streamLen} >>\nstream\n${stream}\nendstream\nendobj\n`,
    `5 0 obj\n${fontObj}\nendobj\n`,
  ];

  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [0];
  for (const obj of objects) {
    offsets.push(Buffer.byteLength(pdf, 'utf8'));
    pdf += obj;
  }

  const xrefOffset = Buffer.byteLength(pdf, 'utf8');
  pdf += `xref\n0 ${objects.length + 1}\n`;
  pdf += '0000000000 65535 f \n';
  for (let i = 1; i <= objects.length; i++) {
    pdf += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
  }
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n`;
  pdf += `startxref\n${xrefOffset}\n%%EOF`;

  return Buffer.from(pdf, 'utf8');
}
