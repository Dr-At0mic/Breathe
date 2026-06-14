import { Injectable, Logger } from '@nestjs/common';
import { RedisService } from '../../../shared/redis/redis.service';
import {
  MlForecastClient,
  MlCityForecast,
  MlForecastResult,
} from './ml-forecast.client';

const EARTH_RADIUS_KM = 6371;
const CACHE_KEY = 'ml:forecast:all';

export interface NearestForecast {
  city: MlCityForecast;
  distanceKm: number;
  modelVersion: string;
  asof: string;
}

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
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.sqrt(Math.min(1, a)));
}

/**
 * Orchestrates ML forecasts: calls the microservice, caches the full city list
 * in Redis, and snaps an arbitrary lat/lon to the nearest trained city.
 */
@Injectable()
export class PredictionService {
  private readonly logger = new Logger(PredictionService.name);

  constructor(
    private readonly client: MlForecastClient,
    private readonly redis: RedisService,
  ) {}

  enabled(): boolean {
    return this.client.enabled();
  }

  private get cacheTtlSec(): number {
    const n = parseInt(process.env.ML_FORECAST_CACHE_TTL_SEC || '900', 10);
    return Number.isFinite(n) && n > 0 ? n : 900;
  }

  async getAllForecasts(): Promise<MlForecastResult> {
    if (this.redis.enabled()) {
      const cached = await this.redis.get(CACHE_KEY);
      if (cached) {
        try {
          return JSON.parse(cached) as MlForecastResult;
        } catch {
          /* fall through to refetch */
        }
      }
    }
    const result = await this.client.getForecast();
    if (this.redis.enabled()) {
      await this.redis
        .setex(CACHE_KEY, this.cacheTtlSec, JSON.stringify(result))
        .catch(() => undefined);
    }
    return result;
  }

  async getNearestForecast(
    lat: number,
    lon: number,
  ): Promise<NearestForecast | null> {
    const all = await this.getAllForecasts();
    if (!all.predictions.length) return null;

    let best: MlCityForecast | null = null;
    let bestDist = Infinity;
    for (const p of all.predictions) {
      if (p.lat == null || p.lon == null) continue;
      const d = haversineKm(lat, lon, p.lat, p.lon);
      if (d < bestDist) {
        bestDist = d;
        best = p;
      }
    }
    if (!best) return null;
    return {
      city: best,
      distanceKm: Math.round(bestDist * 10) / 10,
      modelVersion: all.modelVersion,
      asof: all.asof,
    };
  }
}
