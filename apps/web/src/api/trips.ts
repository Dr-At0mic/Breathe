import { api } from './client';
import type { TripDetail, TripSummary } from '../types';

type TripListResponse = {
  upcoming?: TripSummary[];
  drafts?: TripSummary[];
  trips?: TripSummary[];
};

function pickList(data: TripListResponse, key: 'upcoming' | 'drafts'): TripSummary[] {
  if (Array.isArray(data[key])) return data[key]!;
  if (Array.isArray(data.trips)) return data.trips;
  return [];
}

export const tripsApi = {
  listUpcoming(limit = 20) {
    return api.get<TripListResponse>('/trips', { params: { status: 'upcoming', limit } })
      .then((r) => pickList(r.data, 'upcoming'));
  },
  listDrafts(limit = 20) {
    return api.get<TripListResponse>('/trips', { params: { status: 'draft', limit } })
      .then((r) => pickList(r.data, 'drafts'));
  },
  get(id: string) {
    return api.get<TripDetail>(`/trips/${id}`, { params: { compareWithPrimarySaved: true } }).then((r) => r.data);
  },
  drivingRoute(id: string) {
    return api.get(`/trips/${id}/driving-route`).then((r) => r.data);
  },
  create(body: Record<string, unknown>) {
    return api.post('/trips', body).then((r) => r.data);
  },
  createDraft(body: Record<string, unknown>) {
    return api.post('/trips/drafts', body).then((r) => r.data);
  },
  update(id: string, body: Record<string, unknown>) {
    return api.patch(`/trips/${id}`, body).then((r) => r.data);
  },
  confirm(id: string) {
    return api.post(`/trips/${id}/confirm`).then((r) => r.data);
  },
  complete(id: string) {
    return api.post(`/trips/${id}/complete`).then((r) => r.data);
  },
  remove(id: string) {
    return api.delete(`/trips/${id}`);
  },
};
