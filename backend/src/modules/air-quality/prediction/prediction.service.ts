import { Injectable, Logger } from '@nestjs/common';
import { RedisService } from '../../../shared/redis/redis.service';
import {
  MlCityForecast,
  MlForecastClient,
  MlForecastResult,
} from './ml-forecast.client';

const EARTH_RADIUS_KM = 6371;
const CACHE_KEY = 'breathe:ml:forecast:v1';

export interface NearestForecast {
  forecast: MlCityForecast;
  distanceKm: number;
  modelVersion: string;
  nextHour: string;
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
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.sqrt(a));
}

/**
 * Orchestrates live model forecasts: fetches the full city set from the ML
 * microservice once, caches it in Redis (short TTL aligned to the hourly model
 * cadence), and snaps an arbitrary lat/lon to the nearest trained city.
 */
@Injectable()
export class PredictionService {
  private readonly logger = new Logger(PredictionService.name);

  constructor(
    private readonly ml: MlForecastClient,
    private readonly redis: RedisService,
  ) {}

  enabled(): boolean {
    return this.ml.enabled();
  }

  /** All trained-city forecasts, served from Redis when warm. */
  async getAllForecasts(): Promise<MlForecastResult> {
    const ttl = Number(process.env.ML_FORECAST_CACHE_TTL_SEC) || 1800;

    if (this.redis.enabled()) {
      const cached = await this.redis.get(CACHE_KEY);
      if (cached) {
        try {
          return JSON.parse(cached) as MlForecastResult;
        } catch {
          // fall through to a fresh fetch on malformed cache
        }
      }
    }

    const result = await this.ml.getAllForecasts();

    if (this.redis.enabled()) {
      await this.redis
        .setex(CACHE_KEY, ttl, JSON.stringify(result))
        .catch(() => undefined);
    }
    return result;
  }

  /** Nearest trained-city forecast for an arbitrary coordinate. */
  async getNearestForecast(lat: number, lon: number): Promise<NearestForecast> {
    const all = await this.getAllForecasts();
    if (!all.predictions.length) {
      throw new Error('ML service returned no predictions');
    }

    let best: MlCityForecast | null = null;
    let bestDist = Infinity;
    for (const p of all.predictions) {
      const d = haversineKm(lat, lon, p.lat, p.lon);
      if (d < bestDist) {
        bestDist = d;
        best = p;
      }
    }
    if (!best) throw new Error('No nearest city found');

    return {
      forecast: best,
      distanceKm: Math.round(bestDist * 10) / 10,
      modelVersion: all.modelVersion,
      nextHour: all.nextHour,
    };
  }
}
