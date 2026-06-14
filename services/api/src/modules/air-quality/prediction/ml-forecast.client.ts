import { Injectable, Logger } from '@nestjs/common';

export interface MlCityForecast {
  city: string;
  lat: number | null;
  lon: number | null;
  pm25: number;
  pm10: number;
  no2: number;
  us_aqi: number;
  category: string;
}

export interface MlForecastResult {
  modelVersion: string;
  asof: string;
  targetCols: string[];
  predictions: MlCityForecast[];
}

/**
 * Thin HTTP client for the FastAPI ML inference microservice (`model-serving`).
 * Uses native fetch with a timeout + small retry budget.
 */
@Injectable()
export class MlForecastClient {
  private readonly logger = new Logger(MlForecastClient.name);

  private get baseUrl(): string | null {
    return process.env.ML_SERVICE_URL?.replace(/\/+$/, '') || null;
  }

  private get timeoutMs(): number {
    const n = parseInt(process.env.ML_SERVICE_TIMEOUT_MS || '8000', 10);
    return Number.isFinite(n) && n > 0 ? n : 8000;
  }

  private get retries(): number {
    const n = parseInt(process.env.ML_SERVICE_RETRIES || '2', 10);
    return Number.isFinite(n) && n >= 0 ? n : 2;
  }

  enabled(): boolean {
    return this.baseUrl !== null;
  }

  private mlHeaders(): Record<string, string> {
    const key = process.env.ML_SERVICE_API_KEY?.trim();
    return key ? { 'X-API-Key': key } : {};
  }

  private async fetchJson(url: string): Promise<unknown> {
    let lastErr: unknown;
    for (let attempt = 0; attempt <= this.retries; attempt++) {
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), this.timeoutMs);
      try {
        const res = await fetch(url, {
          signal: ctrl.signal,
          headers: this.mlHeaders(),
        });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        return await res.json();
      } catch (e) {
        lastErr = e;
      } finally {
        clearTimeout(timer);
      }
    }
    throw lastErr ?? new Error('ML service request failed');
  }

  /** GET /forecast — predictions for all cities. */
  async getForecast(): Promise<MlForecastResult> {
    if (!this.baseUrl) throw new Error('ML_SERVICE_URL not configured');
    const raw = (await this.fetchJson(`${this.baseUrl}/forecast`)) as {
      model_version: string;
      asof: string;
      target_cols: string[];
      predictions: MlCityForecast[];
    };
    return {
      modelVersion: raw.model_version,
      asof: raw.asof,
      targetCols: raw.target_cols,
      predictions: raw.predictions,
    };
  }

  /** GET /graph — spatial city graph for admin visualization. */
  async getGraph(): Promise<unknown> {
    if (!this.baseUrl) throw new Error('ML_SERVICE_URL not configured');
    return this.fetchJson(`${this.baseUrl}/graph`);
  }

  /** GET /evaluate/live-2h — live 2h accuracy evaluation. */
  async getLiveAccuracy(): Promise<unknown> {
    if (!this.baseUrl) throw new Error('ML_SERVICE_URL not configured');
    return this.fetchJson(`${this.baseUrl}/evaluate/live-2h`);
  }

  /** GET /healthz — model load status. */
  async getHealth(): Promise<unknown> {
    if (!this.baseUrl) throw new Error('ML_SERVICE_URL not configured');
    return this.fetchJson(`${this.baseUrl}/healthz`);
  }
}
