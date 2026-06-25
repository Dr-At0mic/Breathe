import { api } from './client';
import { isDummyDataEnabled } from '../config/dummyMode';
import {
  getDummyComposition,
  getDummyCurrent,
  getDummyDaily,
  getDummyForecastExtras,
  getDummyHomeBundle,
  getDummyHourly,
  getDummyRecommendations,
} from '../data/dummyData';
import type { AirQualityParams, HomeBundle, PredictedAqi } from '../types';

function q(params: AirQualityParams & Record<string, unknown> = {}) {
  const out: Record<string, string | number> = {};
  if (params.lat != null) out.lat = params.lat;
  if (params.lon != null) out.lon = params.lon;
  if (params.placeId) out.placeId = params.placeId;
  if (params.units) out.units = params.units;
  Object.assign(out, params);
  return out;
}

/** When `VITE_ENABLE_DUMMY_DATA` is unset/false, all methods call the real API. */
export const airQualityApi = {
  homeBundle(params: AirQualityParams) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyHomeBundle());
    return api.get<HomeBundle>('/air-quality/home-bundle', { params: q({ ...params }) }).then((r) => r.data);
  },
  predicted(params: AirQualityParams & { startDate?: string; endDate?: string }) {
    if (isDummyDataEnabled) {
      const c = getDummyCurrent();
      return Promise.resolve({
        aqi: c.aqi,
        quote: c.narrative,
        metrics: { pm25: String(c.metrics?.pm25?.value ?? ''), o3: '08', uv: 'Moderate' },
        safetyRangeValue: c.aqi / 200,
        source: 'heuristic' as const,
      } satisfies PredictedAqi);
    }
    return api.get<PredictedAqi>('/air-quality/predicted', { params: q({ ...params }) }).then((r) => r.data);
  },
  current(params: AirQualityParams) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyCurrent());
    return api.get('/air-quality/current', { params: q({ ...params }) }).then((r) => r.data);
  },
  hourly(params: AirQualityParams, hours = 24) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyHourly(hours));
    return api.get('/air-quality/forecast/hourly', { params: q({ ...params, hours }) }).then((r) => r.data);
  },
  daily(params: AirQualityParams, startDate: string, endDate: string) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyDaily());
    return api.get('/air-quality/forecast/daily', { params: q({ ...params, startDate, endDate }) }).then((r) => r.data);
  },
  recommendations(params: AirQualityParams) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyRecommendations());
    return api.get('/air-quality/recommendations', { params: q({ ...params }) }).then((r) => r.data);
  },
  forecastExtras(params: AirQualityParams) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyForecastExtras());
    return api.get('/air-quality/forecast-extras', { params: q({ ...params }) }).then((r) => r.data);
  },
  composition(params: AirQualityParams) {
    if (isDummyDataEnabled) return Promise.resolve(getDummyComposition());
    return api.get('/air-quality/composition', { params: q({ ...params }) }).then((r) => r.data);
  },
};
