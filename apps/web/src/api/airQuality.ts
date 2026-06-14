import { api } from './client';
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

export const airQualityApi = {
  homeBundle(params: AirQualityParams) {
    return api.get<HomeBundle>('/air-quality/home-bundle', { params: q({ ...params }) }).then((r) => r.data);
  },
  predicted(params: AirQualityParams & { startDate?: string; endDate?: string }) {
    return api.get<PredictedAqi>('/air-quality/predicted', { params: q({ ...params }) }).then((r) => r.data);
  },
  current(params: AirQualityParams) {
    return api.get('/air-quality/current', { params: q({ ...params }) }).then((r) => r.data);
  },
  hourly(params: AirQualityParams, hours = 24) {
    return api.get('/air-quality/forecast/hourly', { params: q({ ...params, hours }) }).then((r) => r.data);
  },
  daily(params: AirQualityParams, startDate: string, endDate: string) {
    return api.get('/air-quality/forecast/daily', { params: q({ ...params, startDate, endDate }) }).then((r) => r.data);
  },
  recommendations(params: AirQualityParams) {
    return api.get('/air-quality/recommendations', { params: q({ ...params }) }).then((r) => r.data);
  },
  forecastExtras(params: AirQualityParams) {
    return api.get('/air-quality/forecast-extras', { params: q({ ...params }) }).then((r) => r.data);
  },
  composition(params: AirQualityParams) {
    return api.get('/air-quality/composition', { params: q({ ...params }) }).then((r) => r.data);
  },
};
