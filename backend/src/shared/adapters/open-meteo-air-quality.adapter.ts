import { Injectable, Logger } from '@nestjs/common';
import {
  AirQualityAdapter,
  AirQualityCurrent,
  AirQualityForecastDay,
  AirQualityForecastSlot,
  AirQualityHistoricalPoint,
  AirQualityMetrics,
} from './air-quality.adapter';

function aqiLevel(aqi: number): string {
  if (aqi <= 50) return 'Good';
  if (aqi <= 100) return 'Moderate';
  if (aqi <= 150) return 'Unhealthy for Sensitive';
  if (aqi <= 200) return 'Unhealthy';
  if (aqi <= 300) return 'Very Unhealthy';
  return 'Hazardous';
}

function narrativeForAqi(aqi: number): string {
  if (aqi <= 50) {
    return 'Air quality is good for most people. Outdoor activities are a good choice.';
  }
  if (aqi <= 100) {
    return 'Air quality is acceptable; unusually sensitive people may consider reducing prolonged outdoor exertion.';
  }
  if (aqi <= 150) {
    return 'Members of sensitive groups may experience health effects; the general public is less likely to be affected.';
  }
  if (aqi <= 200) {
    return 'Some members of the general public may experience health effects; sensitive groups should reduce outdoor exertion.';
  }
  if (aqi <= 300) {
    return 'Health alert: everyone may begin to experience serious health effects.';
  }
  return 'Health warning of emergency conditions; everyone is likely to be affected.';
}

function recommendationForAverage(aqi: number): string {
  if (aqi <= 50) return 'Excellent conditions expected for outdoor time.';
  if (aqi <= 100) return 'Generally fine outdoors; sensitive individuals should watch peak pollution hours.';
  if (aqi <= 150) return 'Sensitive groups should limit long or intense outdoor activity.';
  return 'Consider reducing outdoor activity and monitoring official advisories.';
}

function pickAqi(us?: number | null, eu?: number | null): number {
  if (us != null && !Number.isNaN(us)) return Math.round(us);
  if (eu != null && !Number.isNaN(eu)) return Math.round(eu);
  return 50;
}

type OpenMeteoAqJson = {
  current?: {
    time?: string;
    us_aqi?: number | null;
    european_aqi?: number | null;
    pm10?: number | null;
    pm2_5?: number | null;
    ozone?: number | null;
    nitrogen_dioxide?: number | null;
    sulphur_dioxide?: number | null;
    carbon_monoxide?: number | null;
    /** Surface CO₂ from CAMS global GHG / composition models (ppm). */
    carbon_dioxide?: number | null;
  };
  hourly?: {
    time?: string[];
    us_aqi?: (number | null)[];
    pm2_5?: (number | null)[];
  };
};

@Injectable()
export class OpenMeteoAirQualityAdapter implements AirQualityAdapter {
  private readonly logger = new Logger(OpenMeteoAirQualityAdapter.name);
  private readonly airUrl: string;

  constructor() {
    this.airUrl =
      process.env.OPEN_METEO_AIR_URL ??
      'https://air-quality-api.open-meteo.com/v1/air-quality';
  }

  private async fetchJson<T>(url: string): Promise<T> {
    const timeoutMs =
      Number(process.env.OPEN_METEO_FETCH_TIMEOUT_MS) || 15_000;
    const maxAttempts = Math.min(
      5,
      Math.max(1, Number(process.env.OPEN_METEO_FETCH_RETRIES) || 3),
    );
    let lastErr: unknown;
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        const res = await fetch(url, {
          signal: AbortSignal.timeout(timeoutMs),
        });
        if (!res.ok) {
          const text = await res.text().catch(() => '');
          throw new Error(`Open-Meteo HTTP ${res.status}: ${text.slice(0, 200)}`);
        }
        const body = (await res.json()) as T & {
          error?: boolean;
          reason?: string;
        };
        if (body && typeof body === 'object' && body.error) {
          throw new Error(`Open-Meteo: ${body.reason ?? 'unknown error'}`);
        }
        return body;
      } catch (e) {
        lastErr = e;
        if (attempt < maxAttempts) {
          await new Promise((r) => setTimeout(r, 400 * attempt));
        }
      }
    }
    throw lastErr instanceof Error
      ? lastErr
      : new Error(String(lastErr));
  }

  async getCurrent(
    lat: number,
    lon: number,
    _units = 'metric',
  ): Promise<AirQualityCurrent> {
    const aqParams = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      current: [
        'us_aqi',
        'european_aqi',
        'pm10',
        'pm2_5',
        'ozone',
        'nitrogen_dioxide',
        'sulphur_dioxide',
        'carbon_monoxide',
        'carbon_dioxide',
      ].join(','),
    });
    let aq: OpenMeteoAqJson;
    try {
      aq = await this.fetchJson<OpenMeteoAqJson>(`${this.airUrl}?${aqParams}`);
    } catch (e) {
      this.logger.error((e as Error).message);
      throw e;
    }

    const c = aq.current ?? {};
    const aqi = pickAqi(c.us_aqi, c.european_aqi);
    const metrics: AirQualityMetrics = {};

    if (c.pm2_5 != null) metrics.pm25 = { value: c.pm2_5, unit: 'μg/m³' };
    if (c.pm10 != null) metrics.pm10 = { value: c.pm10, unit: 'μg/m³' };
    if (c.ozone != null) metrics.ozone = { value: c.ozone, unit: 'μg/m³' };
    if (c.nitrogen_dioxide != null) {
      metrics.no2 = { value: c.nitrogen_dioxide, unit: 'μg/m³' };
    }
    if (c.sulphur_dioxide != null) {
      metrics.so2 = { value: c.sulphur_dioxide, unit: 'μg/m³' };
    }
    if (c.carbon_monoxide != null) {
      metrics.co = { value: c.carbon_monoxide, unit: 'μg/m³' };
    }
    if (c.carbon_dioxide != null) {
      metrics.co2 = { value: c.carbon_dioxide, unit: 'ppm' };
    }

    return {
      aqi,
      aqiLevel: aqiLevel(aqi),
      narrative: narrativeForAqi(aqi),
      metrics,
      updatedAt: c.time
        ? new Date(c.time).toISOString()
        : new Date().toISOString(),
    };
  }

  async getHourlyForecast(
    lat: number,
    lon: number,
    hours = 24,
  ): Promise<{ slots: AirQualityForecastSlot[] }> {
    const forecastDays = Math.min(16, Math.max(1, Math.ceil(hours / 24)));
    const params = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      hourly: 'us_aqi',
      forecast_days: String(forecastDays),
    });
    const data = await this.fetchJson<OpenMeteoAqJson>(
      `${this.airUrl}?${params}`,
    );
    const times = data.hourly?.time ?? [];
    const values = data.hourly?.us_aqi ?? [];
    const slots: AirQualityForecastSlot[] = [];
    const n = Math.min(hours, times.length, values.length);
    const now = Date.now();
    for (let i = 0; i < n; i++) {
      const t = times[i];
      const raw = values[i];
      const aqi =
        raw != null && !Number.isNaN(raw)
          ? Math.round(raw)
          : pickAqi(null, null);
      const d = t ? new Date(t) : new Date(now + i * 3600000);
      slots.push({
        time: d.toISOString(),
        label: d.toLocaleTimeString('en-GB', {
          hour: '2-digit',
          minute: '2-digit',
        }),
        aqi,
        barHeights: [aqi / 100, aqi / 150, aqi / 200],
        useTertiary: aqi > 100,
      });
    }
    return { slots };
  }

  async getDailyForecast(
    lat: number,
    lon: number,
    startDate: string,
    endDate: string,
  ): Promise<{ days: AirQualityForecastDay[] }> {
    const endDay = new Date(endDate + 'T00:00:00Z');
    const today = new Date();
    today.setUTCHours(0, 0, 0, 0);
    const allPast = endDay < today;

    if (allPast) {
      const params = new URLSearchParams({
        latitude: String(lat),
        longitude: String(lon),
        start_date: startDate,
        end_date: endDate,
        hourly: 'us_aqi,pm2_5',
      });
      const data = await this.fetchJson<OpenMeteoAqJson>(
        `${this.airUrl}?${params}`,
      );
      return {
        days: this.aggregateDaily(
          data.hourly?.time ?? [],
          data.hourly?.us_aqi ?? [],
          startDate,
          endDate,
        ),
      };
    }

    const forecastDays = Math.min(
      16,
      Math.max(
        1,
        Math.ceil(
          (new Date(endDate + 'T12:00:00Z').getTime() -
            Math.min(
              new Date(startDate + 'T12:00:00Z').getTime(),
              Date.now(),
            )) /
            86400000,
        ) + 1,
      ),
    );
    const params = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      hourly: 'us_aqi',
      forecast_days: String(forecastDays),
    });
    const data = await this.fetchJson<OpenMeteoAqJson>(
      `${this.airUrl}?${params}`,
    );
    return {
      days: this.aggregateDaily(
        data.hourly?.time ?? [],
        data.hourly?.us_aqi ?? [],
        startDate,
        endDate,
      ),
    };
  }

  private aggregateDaily(
    times: string[],
    aqis: (number | null)[],
    startDate: string,
    endDate: string,
  ): AirQualityForecastDay[] {
    const dayToSum: Record<string, { sum: number; n: number }> = {};
    for (let i = 0; i < times.length && i < aqis.length; i++) {
      const day = times[i].slice(0, 10);
      const v = aqis[i];
      if (v == null || Number.isNaN(v)) continue;
      if (!dayToSum[day]) dayToSum[day] = { sum: 0, n: 0 };
      dayToSum[day].sum += v;
      dayToSum[day].n += 1;
    }

    const days: AirQualityForecastDay[] = [];
    const cur = new Date(startDate + 'T12:00:00Z');
    const last = new Date(endDate + 'T12:00:00Z');
    while (cur <= last) {
      const key = cur.toISOString().slice(0, 10);
      const agg = dayToSum[key];
      const aqi = agg?.n ? Math.round(agg.sum / agg.n) : pickAqi(null, null);
      days.push({
        date: key,
        label: cur.toLocaleDateString('en-US', {
          month: 'short',
          day: '2-digit',
        }),
        aqi,
        aqiLevel: aqiLevel(aqi),
        progressValue: Math.min(1, aqi / 100),
      });
      cur.setUTCDate(cur.getUTCDate() + 1);
    }
    return days;
  }

  async getHistorical(
    lat: number,
    lon: number,
    startDate: string,
    endDate: string,
    _granularity = 'day',
  ): Promise<{
    trends: AirQualityHistoricalPoint[];
    averageAqi: number;
    recommendation?: string;
  }> {
    const params = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      start_date: startDate,
      end_date: endDate,
      hourly: 'us_aqi,pm2_5',
    });
    const data = await this.fetchJson<OpenMeteoAqJson>(
      `${this.airUrl}?${params}`,
    );
    const times = data.hourly?.time ?? [];
    const usAqi = data.hourly?.us_aqi ?? [];
    const pm25 = data.hourly?.pm2_5 ?? [];

    const dayTo: Record<
      string,
      { aqiSum: number; aqiN: number; pm?: number }
    > = {};
    for (let i = 0; i < times.length; i++) {
      const day = times[i].slice(0, 10);
      const a = usAqi[i];
      const p = pm25[i];
      if (!dayTo[day]) dayTo[day] = { aqiSum: 0, aqiN: 0 };
      if (a != null && !Number.isNaN(a)) {
        dayTo[day].aqiSum += a;
        dayTo[day].aqiN += 1;
      }
      if (p != null && !Number.isNaN(p)) {
        dayTo[day].pm = p;
      }
    }

    const trends: AirQualityHistoricalPoint[] = Object.keys(dayTo)
      .sort()
      .map((date) => {
        const d = dayTo[date];
        const aqi = d.aqiN ? Math.round(d.aqiSum / d.aqiN) : 50;
        return {
          date,
          aqi,
          pm25: d.pm,
        };
      });

    const sum = trends.reduce((s, t) => s + t.aqi, 0);
    const averageAqi = trends.length ? Math.round(sum / trends.length) : 50;

    return {
      trends,
      averageAqi,
      recommendation: recommendationForAverage(averageAqi),
    };
  }
}
