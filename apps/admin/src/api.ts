import { api } from './api/client';

/** Authenticated admin API — all routes require admin JWT; ML proxied server-side. */
export const adminApi = {
  graph: () => api.get('/admin/ml/graph').then((r) => r.data),
  forecast: () => api.get('/admin/ml/forecast').then((r) => r.data),
  liveAccuracy: () => api.get('/admin/ml/live-accuracy').then((r) => r.data),
  composition: (lat = 28.6139, lon = 77.209) =>
    api.get('/admin/air-quality/composition', { params: { lat, lon } }).then((r) => r.data),
  health: () => api.get('/admin/ml/health').then((r) => r.data),
  driftLatest: () => api.get('/admin/ml/drift').then((r) => r.data),
  captureDrift: () => api.post('/admin/ml/drift/capture').then((r) => r.data),
  driftHistory: (limit = 50) =>
    api.get('/admin/ml/drift/history', { params: { limit } }).then((r) => r.data),
  modelVersions: () => api.get('/admin/ml/versions').then((r) => r.data),
  registerModelVersion: (body: {
    version: string;
    artifactHash?: string;
    parityOk?: boolean;
    notes?: string;
  }) => api.post('/admin/ml/versions/register', body).then((r) => r.data),
  users: (limit = 50, offset = 0) =>
    api.get('/admin/users', { params: { limit, offset } }).then((r) => r.data),
  trips: (limit = 50, status?: string, offset = 0) =>
    api.get('/admin/trips', { params: { limit, offset, status } }).then((r) => r.data),
};
