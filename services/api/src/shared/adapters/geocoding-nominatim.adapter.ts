import { Injectable, Logger } from '@nestjs/common';
import { Agent, fetch as undiciFetch } from 'undici';
import { GeocodingAdapter, PlaceResult } from './geocoding.adapter';
import { GeocodingStubAdapter } from './geocoding-stub.adapter';

/**
 * Free reverse + forward geocoding via OpenStreetMap Nominatim.
 * Results should be cached by [LocationService] in `coordinate_place_lookup` to limit requests.
 *
 * Policy: https://operations.osmfoundation.org/policies/nominatim/ — set NOMINATIM_USER_AGENT.
 *
 * Node’s global `fetch` uses Undici with a short default **connect** timeout (~10s), which often
 * fails on slow networks. We use `undici`’s [Agent] with NOMINATIM_CONNECT_TIMEOUT_MS /
 * NOMINATIM_FETCH_TIMEOUT_MS and a few retries on transient errors.
 */
@Injectable()
export class GeocodingNominatimAdapter implements GeocodingAdapter {
  constructor(private readonly stubFallback: GeocodingStubAdapter) {}

  private readonly logger = new Logger(GeocodingNominatimAdapter.name);
  private readonly baseUrl =
    process.env.NOMINATIM_BASE_URL?.replace(/\/$/, '') ||
    'https://nominatim.openstreetmap.org';
  private readonly userAgent =
    process.env.NOMINATIM_USER_AGENT?.trim() ||
    'BreatheAirQuality/1.0 (local dev; https://github.com/)';

  async search(query: string, limit = 10, _types?: string): Promise<PlaceResult[]> {
    const q = query?.trim();
    if (!q) return [];

    const url = new URL(`${this.baseUrl}/search`);
    url.searchParams.set('q', q);
    url.searchParams.set('format', 'jsonv2');
    url.searchParams.set('limit', String(Math.min(Math.max(limit, 1), 20)));
    url.searchParams.set('addressdetails', '1');

    try {
      const rows = await this.fetchJson<unknown[]>(url);
      if (!Array.isArray(rows)) return [];
      return rows
        .map((r) => this.rowToPlace(r))
        .filter((p): p is PlaceResult => p !== null);
    } catch (e) {
      this.logger.warn(`Nominatim search failed: ${(e as Error).message}`);
      return [];
    }
  }

  async getPlaceDetails(placeId: string): Promise<PlaceResult | null> {
    const coordPair =
      /^picked-(-?\d+(?:\.\d+)?)-(-?\d+(?:\.\d+)?)$/.exec(placeId) ||
      /^rev-(-?\d+(?:\.\d+)?)-(-?\d+(?:\.\d+)?)$/.exec(placeId);
    if (coordPair) {
      const lat = parseFloat(coordPair[1]);
      const lon = parseFloat(coordPair[2]);
      if (Number.isFinite(lat) && Number.isFinite(lon)) {
        if (placeId.startsWith('picked-')) {
          return this.syntheticFromCoords(placeId, lat, lon);
        }
        const fromNom = await this.reverseGeocode(lat, lon);
        return fromNom ?? this.syntheticFromCoords(placeId, lat, lon);
      }
    }

    if (placeId.startsWith('nm:')) {
      const raw = placeId.slice(3);
      const url = new URL(`${this.baseUrl}/lookup`);
      url.searchParams.set('format', 'jsonv2');
      url.searchParams.set('place_ids', raw);
      try {
        const rows = await this.fetchJson<unknown[]>(url);
        const first = Array.isArray(rows) && rows.length > 0 ? rows[0] : null;
        return this.rowToPlace(first);
      } catch (e) {
        this.logger.warn(`Nominatim lookup failed: ${(e as Error).message}`);
        return null;
      }
    }

    const googleHit = await this.googlePlaceDetails(placeId);
    if (googleHit) return googleHit;

    return this.stubFallback.getPlaceDetails(placeId);
  }

  async reverseGeocode(lat: number, lon: number): Promise<PlaceResult | null> {
    const url = new URL(`${this.baseUrl}/reverse`);
    url.searchParams.set('lat', String(lat));
    url.searchParams.set('lon', String(lon));
    url.searchParams.set('format', 'jsonv2');
    url.searchParams.set('addressdetails', '1');
    url.searchParams.set('zoom', '16');

    try {
      const row = await this.fetchJson<Record<string, unknown>>(url);
      if (!row || typeof row !== 'object') return null;
      const err = row.error as string | undefined;
      if (err) {
        this.logger.warn(`Nominatim reverse: ${err}`);
        return null;
      }
      return this.rowToPlace(row, lat, lon);
    } catch (e) {
      this.logger.warn(`Nominatim reverse failed: ${(e as Error).message}`);
      return null;
    }
  }

  private nominatimTiming(): {
    connectMs: number;
    bodyMs: number;
    attempts: number;
  } {
    const connectMs = Math.max(
      15000,
      parseInt(process.env.NOMINATIM_CONNECT_TIMEOUT_MS || '35000', 10) ||
        35000,
    );
    const bodyMs = Math.max(
      25000,
      parseInt(process.env.NOMINATIM_FETCH_TIMEOUT_MS || '60000', 10) || 60000,
    );
    const attempts = Math.min(
      5,
      Math.max(1, parseInt(process.env.NOMINATIM_FETCH_RETRIES || '3', 10) || 3),
    );
    return { connectMs, bodyMs, attempts };
  }

  private formatFetchError(e: unknown): Error {
    const err = e as Error & { cause?: { code?: string; message?: string } };
    const c = err.cause;
    const hint = c
      ? ` (${[c.code, c.message].filter(Boolean).join(': ')})`
      : '';
    return new Error(`${err.message || 'fetch failed'}${hint}`);
  }

  private async fetchJson<T>(target: URL): Promise<T> {
    const { connectMs, bodyMs, attempts } = this.nominatimTiming();
    const dispatcher = new Agent({
      connectTimeout: connectMs,
      headersTimeout: bodyMs,
      bodyTimeout: bodyMs,
    });

    let lastErr: unknown = null;

    for (let attempt = 1; attempt <= attempts; attempt++) {
      try {
        const res = await undiciFetch(target.toString(), {
          dispatcher,
          headers: {
            'User-Agent': this.userAgent,
            Accept: 'application/json',
          },
          signal: AbortSignal.timeout(bodyMs + 15_000),
        });

        if (!res.ok) {
          throw new Error(`HTTP ${res.status}`);
        }

        return (await res.json()) as T;
      } catch (e) {
        lastErr = e;
        const msg = (e as Error).message ?? '';
        const httpMatch = /^HTTP (\d{3})$/.exec(msg);
        if (httpMatch) {
          const code = parseInt(httpMatch[1], 10);
          if (code >= 400 && code < 500 && code !== 429) {
            throw this.formatFetchError(e);
          }
        }
        if (attempt >= attempts) {
          throw this.formatFetchError(e);
        }
        await new Promise((r) => setTimeout(r, 600 * attempt));
      }
    }

    throw this.formatFetchError(lastErr);
  }

  private rowToPlace(row: unknown, fallbackLat?: number, fallbackLon?: number): PlaceResult | null {
    if (!row || typeof row !== 'object') return null;
    const o = row as Record<string, unknown>;
    const rawPlaceId = o.place_id;
    const lat = typeof o.lat === 'string' ? parseFloat(o.lat) : typeof o.lat === 'number' ? o.lat : fallbackLat;
    const lon =
      typeof o.lon === 'string' ? parseFloat(o.lon) : typeof o.lon === 'number' ? o.lon : fallbackLon;
    if (lat == null || lon == null || !Number.isFinite(lat) || !Number.isFinite(lon)) {
      return null;
    }

    const address = (o.address ?? {}) as Record<string, string>;
    const displayName = this.shortDisplayName(lat, lon, {
      display_name: typeof o.display_name === 'string' ? o.display_name : '',
      address,
    });

    const placeId =
      rawPlaceId != null && String(rawPlaceId).length > 0 ? `nm:${rawPlaceId}` : `rev-${lat}-${lon}`;

    const addrStr =
      typeof o.display_name === 'string' && o.display_name.length > 0
        ? o.display_name
        : displayName;

    return {
      placeId,
      displayName,
      address: addrStr,
      lat,
      lon,
      type: typeof o.type === 'string' ? o.type : undefined,
      bounds: this.boundsFromLatLon(lat, lon),
    };
  }

  private shortDisplayName(
    fallbackLat: number,
    fallbackLon: number,
    data: { display_name: string; address: Record<string, string> },
  ): string {
    const a = data.address ?? {};
    const primary =
      a.city ||
      a.town ||
      a.village ||
      a.hamlet ||
      a.suburb ||
      a.neighbourhood ||
      a.residential ||
      a.locality ||
      a.municipality;
    const admin =
      a.state_district ||
      a.county ||
      a.region ||
      a.state ||
      a.province;
    const country = a.country;

    const parts: string[] = [];
    if (primary) parts.push(primary);
    if (admin && admin !== primary) {
      if (!primary) parts.push(admin);
      else parts.push(admin);
    } else if (!primary && admin) {
      parts.push(admin);
    }

    const distinct = parts.filter(Boolean).filter((v, i, arr) => arr.indexOf(v) === i);
    let label = distinct.join(', ');
    if (country && label && !label.toLowerCase().includes(country.toLowerCase())) {
      label = `${label}, ${country}`;
    }
    if (label.length > 120) label = label.slice(0, 117) + '…';
    if (label.trim().length > 0) return label.trim();

    const dn = data.display_name.trim();
    if (dn) {
      return dn
        .split(',')
        .slice(0, 3)
        .map((s) => s.trim())
        .join(', ')
        .slice(0, 120);
    }
    return `Location (${fallbackLat.toFixed(2)}, ${fallbackLon.toFixed(2)})`;
  }

  private boundsFromLatLon(lat: number, lon: number): PlaceResult['bounds'] {
    const d = 0.05;
    return { north: lat + d, south: lat - d, east: lon + d, west: lon - d };
  }

  /** Map-picker / offline-safe: coordinates are already in the id. */
  private syntheticFromCoords(
    placeId: string,
    lat: number,
    lon: number,
  ): PlaceResult {
    const label = `Location (${lat.toFixed(4)}, ${lon.toFixed(4)})`;
    return {
      placeId,
      displayName: label,
      address: label,
      lat,
      lon,
      type: 'coordinate',
      bounds: this.boundsFromLatLon(lat, lon),
    };
  }

  /** Resolve Google `ChIJ…` style place_ids when GOOGLE_PLACES_API_KEY is set. */
  private async googlePlaceDetails(placeId: string): Promise<PlaceResult | null> {
    const key = process.env.GOOGLE_PLACES_API_KEY?.trim();
    if (!key || placeId.length < 4) return null;
    if (placeId.startsWith('nm:') || placeId.startsWith('picked-')) return null;

    const url = new URL('https://maps.googleapis.com/maps/api/place/details/json');
    url.searchParams.set('place_id', placeId);
    url.searchParams.set(
      'fields',
      'geometry/location,formatted_address,name,types',
    );
    url.searchParams.set('key', key);

    try {
      const ms = Math.max(
        3000,
        parseInt(process.env.GOOGLE_PLACES_FETCH_TIMEOUT_MS || '12000', 10) ||
          12000,
      );
      const res = await fetch(url.toString(), {
        signal: AbortSignal.timeout(ms),
      });
      if (!res.ok) return null;
      const body = (await res.json()) as {
        status?: string;
        result?: {
          geometry?: { location?: { lat?: number; lng?: number } };
          formatted_address?: string;
          name?: string;
          types?: string[];
        };
      };
      if (body.status !== 'OK' || !body.result?.geometry?.location) {
        return null;
      }
      const loc = body.result.geometry.location;
      const lat = loc.lat;
      const lng = loc.lng;
      if (
        lat == null ||
        lng == null ||
        !Number.isFinite(lat) ||
        !Number.isFinite(lng)
      ) {
        return null;
      }
      const display =
        body.result.name?.trim() ||
        body.result.formatted_address?.trim() ||
        `Place (${lat.toFixed(4)}, ${lng.toFixed(4)})`;
      const addr = body.result.formatted_address?.trim() || display;
      return {
        placeId,
        displayName: display,
        address: addr,
        lat,
        lon: lng,
        type: body.result.types?.[0],
        bounds: this.boundsFromLatLon(lat, lng),
      };
    } catch (e) {
      this.logger.warn(
        `Google Place Details failed: ${(e as Error).message}`,
      );
      return null;
    }
  }
}
