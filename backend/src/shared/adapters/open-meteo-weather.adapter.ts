import { Injectable, Logger } from '@nestjs/common';
import { WeatherAdapter, WeatherSnapshot } from './weather.adapter';

type OpenMeteoWxJson = {
  current?: {
    time?: string;
    temperature_2m?: number | null;
    relative_humidity_2m?: number | null;
    wind_speed_10m?: number | null;
    wind_direction_10m?: number | null;
    weather_code?: number | null;
  };
};

@Injectable()
export class OpenMeteoWeatherAdapter implements WeatherAdapter {
  private readonly logger = new Logger(OpenMeteoWeatherAdapter.name);
  private readonly weatherUrl: string;

  constructor() {
    this.weatherUrl =
      process.env.OPEN_METEO_WEATHER_URL ??
      'https://api.open-meteo.com/v1/forecast';
  }

  private async fetchJson<T>(url: string): Promise<T> {
    const res = await fetch(url);
    if (!res.ok) {
      const text = await res.text().catch(() => '');
      throw new Error(`Open-Meteo weather HTTP ${res.status}: ${text.slice(0, 200)}`);
    }
    const body = (await res.json()) as T & { error?: boolean; reason?: string };
    if (body && typeof body === 'object' && body.error) {
      throw new Error(`Open-Meteo: ${body.reason ?? 'unknown error'}`);
    }
    return body;
  }

  async getSnapshot(
    lat: number,
    lon: number,
    units = 'metric',
  ): Promise<WeatherSnapshot> {
    const imperial = units === 'imperial';
    const params = new URLSearchParams({
      latitude: String(lat),
      longitude: String(lon),
      current: [
        'temperature_2m',
        'relative_humidity_2m',
        'wind_speed_10m',
        'wind_direction_10m',
      ].join(','),
      temperature_unit: imperial ? 'fahrenheit' : 'celsius',
      wind_speed_unit: imperial ? 'mph' : 'ms',
    });
    try {
      const data = await this.fetchJson<OpenMeteoWxJson>(
        `${this.weatherUrl}?${params}`,
      );
      const c = data.current ?? {};
      const snap: WeatherSnapshot = {
        fetchedAt: c.time
          ? new Date(c.time).toISOString()
          : new Date().toISOString(),
      };
      if (c.temperature_2m != null) {
        snap.temperature = {
          value: c.temperature_2m,
          unit: imperial ? '°F' : '°C',
        };
      }
      if (c.relative_humidity_2m != null) {
        snap.humidity = { value: c.relative_humidity_2m, unit: '%' };
      }
      if (c.wind_speed_10m != null) {
        snap.windSpeed = {
          value: c.wind_speed_10m,
          unit: imperial ? 'mph' : 'm/s',
        };
      }
      if (c.wind_direction_10m != null) {
        snap.windDirectionDegrees = {
          value: c.wind_direction_10m,
          unit: '°',
        };
      }
      if (c.weather_code != null) {
        snap.weatherCode = c.weather_code;
      }
      return snap;
    } catch (e) {
      this.logger.warn((e as Error).message);
      throw e;
    }
  }
}
