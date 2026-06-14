import { api } from './client';
import type { ArchiveJourney, ArchiveSummary, HealthPreferences, SavedLocation } from '../types';

export const userApi = {
  me(opts?: { skipAuthRedirect?: boolean }) {
    return api.get('/users/me', { _skipAuthRedirect: opts?.skipAuthRedirect }).then((r) => r.data);
  },
  patchProfile(body: { displayName?: string; avatarUrl?: string }) {
    return api.patch('/users/me', body).then((r) => r.data);
  },
  uploadAvatar(file: File) {
    const fd = new FormData();
    fd.append('file', file);
    return api.post('/users/me/avatar', fd, {
      headers: { 'Content-Type': 'multipart/form-data' },
    }).then((r) => r.data);
  },
  getHealthPrefs() { return api.get<HealthPreferences>('/users/me/health-preferences').then((r) => r.data); },
  patchHealthPrefs(body: Partial<HealthPreferences>) {
    return api.patch('/users/me/health-preferences', body).then((r) => r.data);
  },
  getNotifications() { return api.get('/users/me/notifications').then((r) => r.data); },
  patchNotifications(enabled: boolean) {
    return api.patch('/users/me/notifications', { enabled }).then((r) => r.data);
  },
};

export const locationsApi = {
  current(lat: number, lon: number) {
    return api.get('/locations/current', { params: { lat, lon, useDeviceLocation: true } }).then((r) => r.data);
  },
  listSaved(search?: string) {
    return api.get<{ locations: SavedLocation[] }>('/locations/saved', { params: { search } }).then((r) => r.data);
  },
  getSaved(id: string) { return api.get(`/locations/saved/${id}`).then((r) => r.data); },
  search(q: string, limit = 8) {
    return api.get('/locations/search', { params: { q, limit } }).then((r) => r.data);
  },
  add(body: Record<string, unknown>) { return api.post('/locations/saved', body).then((r) => r.data); },
  update(id: string, body: Record<string, unknown>) { return api.patch(`/locations/saved/${id}`, body).then((r) => r.data); },
  remove(id: string) { return api.delete(`/locations/saved/${id}`); },
  setPrimary(id: string) { return api.post(`/locations/saved/${id}/set-primary`); },
};

export const archiveApi = {
  summary() { return api.get<ArchiveSummary>('/archive/summary').then((r) => r.data); },
  journeys(limit = 20, offset = 0) {
    return api.get<{ journeys: ArchiveJourney[] }>('/archive/journeys', { params: { limit, offset } }).then((r) => r.data);
  },
  journey(id: string) { return api.get(`/archive/journeys/${id}`).then((r) => r.data); },
  preservation() { return api.get('/archive/preservation').then((r) => r.data); },
  exportCarbon() { return api.post('/archive/export-carbon-report').then((r) => r.data); },
};

export const notificationsApi = {
  list(limit = 30) {
    return api.get<{ items: import('../types').NotificationItem[] }>('/notifications', { params: { limit } }).then((r) => r.data);
  },
  markRead(id: string) {
    return api.patch(`/notifications/${id}/read`).then((r) => r.data);
  },
  markAllRead() {
    return api.post('/notifications/read-all').then((r) => r.data);
  },
};

export const contentApi = {
  help() { return api.get('/content/help').then((r) => r.data); },
};
