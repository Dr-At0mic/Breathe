import { Inject, Injectable } from '@nestjs/common';
import { AIR_QUALITY } from '../../shared/adapters/adapters.module';
import type { AirQualityAdapter } from '../../shared/adapters/air-quality.adapter';
import type { OsrmRoute } from './osrm.types';

export type ScoredRoutePayload = {
  distanceMeters: number;
  durationSeconds: number;
  geometry: OsrmRoute['geometry'];
  aqiAlongRoute: {
    meanAqi: number | null;
    maxAqi: number | null;
    sampleCount: number;
  };
  recommended: boolean;
  rank: number;
};

@Injectable()
export class RouteAqiScoringService {
  constructor(@Inject(AIR_QUALITY) private readonly airQuality: AirQualityAdapter) {}

  /**
   * Samples each route’s GeoJSON LineString, fetches current AQI at sample points
   * (Open-Meteo via [AirQualityAdapter]), then ranks routes.
   */
  async scoreOsrmRoutes(
    routes: OsrmRoute[],
    strategy: 'low_aqi' | 'fastest',
  ): Promise<ScoredRoutePayload[]> {
    if (routes.length === 0) return [];

    const maxSamples = Math.min(
      32,
      Math.max(
        4,
        parseInt(process.env.ROUTE_AQI_MAX_SAMPLES || '20', 10) || 20,
      ),
    );

    type Row = {
      index: number;
      route: OsrmRoute;
      meanAqi: number | null;
      maxAqi: number | null;
      sampleCount: number;
    };

    const rows: Row[] = [];
    for (let i = 0; i < routes.length; i++) {
      const route = routes[i];
      const pts = this.sampleLineString(route.geometry, maxSamples);
      const aqis: number[] = [];
      for (const [lon, lat] of pts) {
        try {
          const cur = await this.airQuality.getCurrent(lat, lon);
          if (cur.aqi >= 0) aqis.push(cur.aqi);
        } catch {
          /* network / provider */
        }
      }
      const meanAqi =
        aqis.length > 0
          ? Math.round(aqis.reduce((a, b) => a + b, 0) / aqis.length)
          : null;
      const maxAqi = aqis.length > 0 ? Math.max(...aqis) : null;
      rows.push({
        index: i,
        route,
        meanAqi,
        maxAqi,
        sampleCount: aqis.length,
      });
    }

    const sorted = [...rows].sort((a, b) => {
      if (strategy === 'fastest') {
        const d = a.route.duration - b.route.duration;
        if (d !== 0) return d;
        return (a.meanAqi ?? 999) - (b.meanAqi ?? 999);
      }
      /* low_aqi: lower mean first; missing AQI last */
      if (a.meanAqi == null && b.meanAqi == null) {
        return a.route.duration - b.route.duration;
      }
      if (a.meanAqi == null) return 1;
      if (b.meanAqi == null) return -1;
      if (a.meanAqi !== b.meanAqi) return a.meanAqi - b.meanAqi;
      return a.route.duration - b.route.duration;
    });

    const recommendedIndex = sorted[0]?.index ?? 0;
    const rankByIndex = new Map<number, number>();
    sorted.forEach((r, ord) => rankByIndex.set(r.index, ord + 1));

    return rows.map((row) => ({
      distanceMeters: row.route.distance,
      durationSeconds: Math.round(row.route.duration),
      geometry: row.route.geometry,
      aqiAlongRoute: {
        meanAqi: row.meanAqi,
        maxAqi: row.maxAqi,
        sampleCount: row.sampleCount,
      },
      recommended: row.index === recommendedIndex,
      rank: rankByIndex.get(row.index) ?? row.index + 1,
    }));
  }

  private sampleLineString(
    geometry: OsrmRoute['geometry'],
    maxPoints: number,
  ): [number, number][] {
    if (!geometry || typeof geometry !== 'object') return [];
    const g = geometry as {
      type?: string;
      coordinates?: [number, number][];
    };
    if (g.type !== 'LineString' || !Array.isArray(g.coordinates)) return [];
    const coords = g.coordinates.filter(
      (c) =>
        Array.isArray(c) &&
        c.length >= 2 &&
        Number.isFinite(c[0]) &&
        Number.isFinite(c[1]),
    ) as [number, number][];
    if (coords.length === 0) return [];
    if (coords.length <= maxPoints) return coords;

    const out: [number, number][] = [];
    const n = maxPoints;
    for (let i = 0; i < n; i++) {
      const t = i / (n - 1);
      const idx = Math.round(t * (coords.length - 1));
      out.push(coords[idx]);
    }
    return out;
  }
}
