import { Injectable } from '@nestjs/common';
import {
  AirQualityAdapter,
  AirQualityCurrent,
  AirQualityForecastSlot,
  AirQualityForecastDay,
  AirQualityHistoricalPoint,
} from './air-quality.adapter';

const AQI_LEVELS = [
  'Good',
  'Moderate',
  'Unhealthy for Sensitive',
  'Unhealthy',
  'Very Unhealthy',
  'Hazardous',
];

function aqiLevel(aqi: number): string {
  if (aqi <= 50) return 'Good';
  if (aqi <= 100) return 'Moderate';
  if (aqi <= 150) return 'Unhealthy for Sensitive';
  if (aqi <= 200) return 'Unhealthy';
  if (aqi <= 300) return 'Very Unhealthy';
  return 'Hazardous';
}

@Injectable()
export class AirQualityStubAdapter implements AirQualityAdapter {
  async getCurrent(
    _lat: number,
    _lon: number,
    units = 'metric',
  ): Promise<AirQualityCurrent> {
    const aqi = 42;
    const temp = units === 'imperial' ? 72 : 22;
    const tempUnit = units === 'imperial' ? '°F' : '°C';
    return {
      aqi,
      aqiLevel: aqiLevel(aqi),
      narrative:
        'The air quality is ideal for most people. Enjoy your outdoor activities.',
      metrics: {
        pm25: { value: 8.4, unit: 'μg/m³' },
        pm10: { value: 12, unit: 'μg/m³' },
        ozone: { value: 22, unit: 'ppb' },
        no2: { value: 8.4, unit: 'ppb' },
        so2: { value: 0.2, unit: 'ppb' },
        humidity: { value: 45, unit: '%' },
        temperature: { value: temp, unit: tempUnit },
        co2: { value: 412, unit: 'ppm' },
      },
      updatedAt: new Date().toISOString(),
    };
  }

  async getHourlyForecast(
    _lat: number,
    _lon: number,
    hours = 24,
  ): Promise<{ slots: AirQualityForecastSlot[] }> {
    const slots: AirQualityForecastSlot[] = [];
    const now = new Date();
    for (let i = 0; i < hours; i++) {
      const d = new Date(now.getTime() + i * 60 * 60 * 1000);
      const aqi = 38 + Math.floor(Math.random() * 20);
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
    _lat: number,
    _lon: number,
    startDate: string,
    endDate: string,
  ): Promise<{ days: AirQualityForecastDay[] }> {
    const days: AirQualityForecastDay[] = [];
    const start = new Date(startDate);
    const end = new Date(endDate);
    let d = start;
    while (d <= end) {
      const aqi = 40 + Math.floor(Math.random() * 30);
      days.push({
        date: d.toISOString().slice(0, 10),
        label: d.toLocaleDateString('en-US', { month: 'short', day: '2-digit' }),
        aqi,
        aqiLevel: aqiLevel(aqi),
        progressValue: aqi / 100,
      });
      d.setDate(d.getDate() + 1);
    }
    return { days };
  }

  async getHistorical(
    _lat: number,
    _lon: number,
    startDate: string,
    endDate: string,
    _granularity = 'day',
  ): Promise<{
    trends: AirQualityHistoricalPoint[];
    averageAqi: number;
    recommendation?: string;
  }> {
    const trends: AirQualityHistoricalPoint[] = [];
    const start = new Date(startDate);
    const end = new Date(endDate);
    let d = start;
    let sum = 0;
    let n = 0;
    while (d <= end) {
      const aqi = 35 + Math.floor(Math.random() * 25);
      trends.push({
        date: d.toISOString().slice(0, 10),
        aqi,
        pm25: 8 + Math.random() * 6,
      });
      sum += aqi;
      n++;
      d.setDate(d.getDate() + 1);
    }
    return {
      trends,
      averageAqi: n ? Math.round(sum / n) : 42,
      recommendation:
        'Excellent conditions expected for coastal walks.',
    };
  }
}
