/** Current surface weather at a point — from a dedicated provider (loosely coupled from air quality). */
export interface WeatherSnapshot {
  temperature?: { value: number; unit: string };
  humidity?: { value: number; unit: string };
  windSpeed?: { value: number; unit: string };
  windDirectionDegrees?: { value: number; unit: string };
  /** Open-Meteo WMO code when available */
  weatherCode?: number;
  fetchedAt: string;
}

export interface WeatherAdapter {
  getSnapshot(
    lat: number,
    lon: number,
    units?: string,
  ): Promise<WeatherSnapshot>;
}
