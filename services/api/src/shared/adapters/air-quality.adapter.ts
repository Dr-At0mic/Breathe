export interface AirQualityMetrics {
  pm25?: { value: number; unit: string };
  pm10?: { value: number; unit: string };
  ozone?: { value: number; unit: string };
  no2?: { value: number; unit: string };
  so2?: { value: number; unit: string };
  /** Carbon monoxide (μg/m³) — distinct from CO₂ (ppm). */
  co?: { value: number; unit: string };
  humidity?: { value: number; unit: string };
  temperature?: { value: number; unit: string };
  co2?: { value: number; unit: string };
  windSpeed?: { value: number; unit: string };
  windDirectionDegrees?: { value: number; unit: string };
}

export interface AirQualityCurrent {
  aqi: number;
  aqiLevel: string;
  narrative: string;
  metrics: AirQualityMetrics;
  updatedAt: string;
}

export interface AirQualityForecastSlot {
  time: string;
  label: string;
  aqi: number;
  barHeights?: number[];
  useTertiary?: boolean;
}

export interface AirQualityForecastDay {
  date: string;
  label: string;
  aqi: number;
  aqiLevel: string;
  progressValue: number;
}

export interface AirQualityHistoricalPoint {
  date: string;
  aqi: number;
  pm25?: number;
}

export interface AirQualityAdapter {
  getCurrent(lat: number, lon: number, units?: string): Promise<AirQualityCurrent>;
  getHourlyForecast(
    lat: number,
    lon: number,
    hours?: number,
  ): Promise<{ slots: AirQualityForecastSlot[] }>;
  getDailyForecast(
    lat: number,
    lon: number,
    startDate: string,
    endDate: string,
  ): Promise<{ days: AirQualityForecastDay[] }>;
  getHistorical(
    lat: number,
    lon: number,
    startDate: string,
    endDate: string,
    granularity?: string,
  ): Promise<{
    trends: AirQualityHistoricalPoint[];
    averageAqi: number;
    recommendation?: string;
  }>;
}
