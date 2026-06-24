import { Injectable } from '@nestjs/common';
import { WeatherAdapter, WeatherSnapshot } from './weather.adapter';

@Injectable()
export class WeatherStubAdapter implements WeatherAdapter {
  async getSnapshot(
    _lat: number,
    _lon: number,
    units = 'metric',
  ): Promise<WeatherSnapshot> {
    const imperial = units === 'imperial';
    return {
      temperature: { value: imperial ? 72 : 22, unit: imperial ? '°F' : '°C' },
      humidity: { value: 45, unit: '%' },
      windSpeed: { value: imperial ? 7 : 3.2, unit: imperial ? 'mph' : 'm/s' },
      windDirectionDegrees: { value: 180, unit: '°' },
      fetchedAt: new Date().toISOString(),
    };
  }
}
