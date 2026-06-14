import {
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import type { OsrmRouteResponse } from './osrm.types';

export type OsrmLonLat = { lon: number; lat: number };

@Injectable()
export class OsrmClient {
  private readonly logger = new Logger(OsrmClient.name);
  private readonly baseUrl: string | null;

  constructor() {
    const u = process.env.OSRM_BASE_URL?.trim();
    this.baseUrl = u && u.length > 0 ? u.replace(/\/$/, '') : null;
  }

  enabled(): boolean {
    return this.baseUrl != null;
  }

  /**
   * GET /route/v1/{profile}/{lon1,lat1;lon2,lat2}[;...]
   */
  async getRoute(input: {
    profile: 'driving' | 'walking' | 'cycling';
    coordinates: OsrmLonLat[];
    alternatives?: boolean;
  }): Promise<OsrmRouteResponse> {
    if (!this.baseUrl) {
      throw new ServiceUnavailableException(
        'OSRM is not configured. Set OSRM_BASE_URL and run the osrm Docker service (see backend/docker-compose.yml).',
      );
    }
    if (input.coordinates.length < 2) {
      throw new ServiceUnavailableException('OSRM requires at least two coordinates.');
    }
    const coordStr = input.coordinates
      .map((c) => `${c.lon},${c.lat}`)
      .join(';');
    const alt = input.alternatives === true ? 'true' : 'false';
    const url = `${this.baseUrl}/route/v1/${input.profile}/${coordStr}?overview=simplified&geometries=geojson&steps=false&alternatives=${alt}`;
    const ms = Math.max(
      3000,
      parseInt(process.env.OSRM_FETCH_TIMEOUT_MS || '20000', 10) || 20000,
    );
    let res: Response;
    try {
      res = await fetch(url, { signal: AbortSignal.timeout(ms) });
    } catch (e) {
      this.logger.warn(`OSRM fetch failed: ${(e as Error).message}`);
      throw new ServiceUnavailableException(
        'Could not reach OSRM routing service.',
      );
    }
    if (!res.ok) {
      const t = await res.text().catch(() => '');
      this.logger.warn(`OSRM HTTP ${res.status}: ${t.slice(0, 200)}`);
      throw new ServiceUnavailableException('OSRM returned an error.');
    }
    const body = (await res.json()) as OsrmRouteResponse;
    if (body.code !== 'Ok' || !Array.isArray(body.routes)) {
      this.logger.warn(
        `OSRM bad response: code=${body.code} message=${body.message ?? ''}`,
      );
      throw new ServiceUnavailableException(
        body.message || `OSRM could not compute a route (${body.code}).`,
      );
    }
    return body;
  }
}
