import { Injectable, Logger } from '@nestjs/common';

/** Next-hour model forecast for a single trained city (µg/m³). */
export interface MlCityForecast {
  city: string;
  nodeIndex: number;
  lat: number;
  lon: number;
  pm25: number;
  pm10: number;
  no2: number;
}

/** Full response from the ML inference microservice `/forecast` endpoint. */
export interface MlForecastResult {
  modelVersion: string;
  timezone: string;
  windowEnd: string;
  nextHour: string;
  targetCols: string[];
  missingCities: string[];
  predictions: MlCityForecast[];
}

interface RawCityForecast {
  city: string;
  node_index: number;
  lat: number;
  lon: number;
  pm25: number;
  pm10: number;
  no2: number;
}

interface RawForecastResult {
  model_version: string;
  timezone: string;
  window_end: string;
  next_hour: string;
  target_cols: string[];
  missing_cities: string[];
  predictions: RawCityForecast[];
}

/**
 * Thin HTTP client for the ML inference microservice (FastAPI + ONNX Runtime).
 * Uses native fetch with timeout + retries, matching the Open-Meteo adapter
 * pattern already used in this codebase.
 */
@Injectable()
export class MlForecastClient {
  private readonly logger = new Logger(MlForecastClient.name);

  private baseUrl(): string | null {
    const url = process.env.ML_SERVICE_URL?.replace(/\/$/, '');
    return url || null;
  }

  enabled(): boolean {
    return this.baseUrl() !== null;
  }

  async getAllForecasts(): Promise<MlForecastResult> {
    const base = this.baseUrl();
    if (!base) throw new Error('ML_SERVICE_URL is not configured');

    const timeoutMs = Number(process.env.ML_SERVICE_TIMEOUT_MS) || 20_000;
    const maxAttempts = Math.min(
      5,
      Math.max(1, Number(process.env.ML_SERVICE_RETRIES) || 2),
    );

    let lastErr: unknown;
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        const res = await fetch(`${base}/forecast`, {
          signal: AbortSignal.timeout(timeoutMs),
        });
        if (!res.ok) {
          const text = await res.text().catch(() => '');
          throw new Error(`ML service HTTP ${res.status}: ${text.slice(0, 200)}`);
        }
        const body = (await res.json()) as RawForecastResult;
        return this.mapResult(body);
      } catch (e) {
        lastErr = e;
        if (attempt < maxAttempts) {
          await new Promise((r) => setTimeout(r, 400 * attempt));
        }
      }
    }
    throw lastErr instanceof Error ? lastErr : new Error(String(lastErr));
  }

  private mapResult(raw: RawForecastResult): MlForecastResult {
    return {
      modelVersion: raw.model_version,
      timezone: raw.timezone,
      windowEnd: raw.window_end,
      nextHour: raw.next_hour,
      targetCols: raw.target_cols ?? [],
      missingCities: raw.missing_cities ?? [],
      predictions: (raw.predictions ?? []).map((p) => ({
        city: p.city,
        nodeIndex: p.node_index,
        lat: p.lat,
        lon: p.lon,
        pm25: p.pm25,
        pm10: p.pm10,
        no2: p.no2,
      })),
    };
  }
}
