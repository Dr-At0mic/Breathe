import { Module } from '@nestjs/common';
import { GeocodingStubAdapter } from './geocoding-stub.adapter';
import { GeocodingNominatimAdapter } from './geocoding-nominatim.adapter';
import { AirQualityStubAdapter } from './air-quality-stub.adapter';
import { WeatherStubAdapter } from './weather-stub.adapter';
import { OpenMeteoAirQualityAdapter } from './open-meteo-air-quality.adapter';
import { OpenMeteoWeatherAdapter } from './open-meteo-weather.adapter';
import { GeocodingAdapter } from './geocoding.adapter';
import { AirQualityAdapter } from './air-quality.adapter';
import { WeatherAdapter } from './weather.adapter';

const GEOCODING = Symbol('GeocodingAdapter');
const AIR_QUALITY = Symbol('AirQualityAdapter');
const WEATHER = Symbol('WeatherAdapter');

export { GEOCODING, AIR_QUALITY, WEATHER };

function useOpenMeteoAir(): boolean {
  return process.env.AIR_QUALITY_PROVIDER?.toLowerCase() === 'openmeteo';
}

function useOpenMeteoWeather(): boolean {
  const w = process.env.WEATHER_PROVIDER?.toLowerCase();
  if (w === 'stub') return false;
  if (w === 'openmeteo') return true;
  return useOpenMeteoAir();
}

function useNominatimGeocoding(): boolean {
  const g = process.env.GEOCODING_PROVIDER?.toLowerCase().trim();
  return g === 'nominatim' || g === 'openstreetmap' || g === 'osm';
}

@Module({
  providers: [
    GeocodingStubAdapter,
    GeocodingNominatimAdapter,
    AirQualityStubAdapter,
    WeatherStubAdapter,
    OpenMeteoAirQualityAdapter,
    OpenMeteoWeatherAdapter,
    {
      provide: GEOCODING,
      useFactory: (
        stub: GeocodingStubAdapter,
        nominatim: GeocodingNominatimAdapter,
      ): GeocodingAdapter =>
        useNominatimGeocoding() ? nominatim : stub,
      inject: [GeocodingStubAdapter, GeocodingNominatimAdapter],
    },
    {
      provide: AIR_QUALITY,
      useFactory: (
        stub: AirQualityStubAdapter,
        openMeteo: OpenMeteoAirQualityAdapter,
      ): AirQualityAdapter => (useOpenMeteoAir() ? openMeteo : stub),
      inject: [AirQualityStubAdapter, OpenMeteoAirQualityAdapter],
    },
    {
      provide: WEATHER,
      useFactory: (
        stub: WeatherStubAdapter,
        openMeteo: OpenMeteoWeatherAdapter,
      ): WeatherAdapter => (useOpenMeteoWeather() ? openMeteo : stub),
      inject: [WeatherStubAdapter, OpenMeteoWeatherAdapter],
    },
  ],
  exports: [GEOCODING, AIR_QUALITY, WEATHER],
})
export class AdaptersModule {}
