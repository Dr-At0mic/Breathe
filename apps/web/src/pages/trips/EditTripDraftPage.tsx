import { useEffect, useState } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { airQualityApi } from '../../api/airQuality';
import { locationsApi } from '../../api/user';
import type { PredictedAqi } from '../../types';
import { CyberButton, PageFrame } from '../../components/cyber';
import '../../styles/home.css';

export default function EditTripDraftPage() {
  const { id } = useParams<{ id: string }>();
  const nav = useNavigate();
  const { data: trip } = useQuery({ queryKey: ['trip', id], queryFn: () => tripsApi.get(id!), enabled: !!id });

  const [tripName, setTripName] = useState('');
  const [destination, setDestination] = useState('');
  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');
  const [transportMode, setTransportMode] = useState('car');
  const [lat, setLat] = useState<number | undefined>();
  const [lon, setLon] = useState<number | undefined>();

  useEffect(() => {
    if (trip) {
      setTripName(trip.tripName || '');
      setDestination(trip.destination || '');
      setStartDate(trip.startDate || '');
      setEndDate(trip.endDate || '');
      setTransportMode(trip.transportMode || 'car');
    }
  }, [trip]);

  useEffect(() => {
    if (!destination || destination.length < 2) return;
    locationsApi.search(destination).then((r) => {
      const first = (r as { results?: Array<{ lat: number; lon: number }> }).results?.[0];
      if (first) { setLat(first.lat); setLon(first.lon); }
    }).catch(() => undefined);
  }, [destination]);

  const predParams = lat != null && lon != null
    ? { lat, lon, units: 'metric' as const }
    : undefined;

  const { data: predicted } = useQuery<PredictedAqi>({
    queryKey: ['predicted', id, lat, lon, startDate, endDate],
    queryFn: () => airQualityApi.predicted({ ...predParams!, startDate, endDate }),
    enabled: !!trip && predParams != null,
  });

  const save = useMutation({
    mutationFn: () => tripsApi.update(id!, { tripName, destination, startDate, endDate, transportMode }),
    onSuccess: () => nav('/trips'),
  });

  const confirm = useMutation({
    mutationFn: () => tripsApi.confirm(id!),
    onSuccess: () => nav('/trips'),
  });

  if (!trip) return <p className="app-loading">Loading draft…</p>;

  return (
    <PageFrame title="Edit Draft" titleDataText="DRAFT" subtitle="Adjust trip parameters and confirm when ready">
      <section className="cyber-card cyber-chamfer app-stack">
        <div className="app-field">
          <label htmlFor="trip-name">Trip name</label>
          <input id="trip-name" value={tripName} onChange={(e) => setTripName(e.target.value)} />
        </div>
        <div className="app-field">
          <label htmlFor="trip-dest">Destination</label>
          <input id="trip-dest" value={destination} onChange={(e) => setDestination(e.target.value)} />
        </div>
        <div className="row-2">
          <div className="app-field">
            <label htmlFor="trip-start">Start</label>
            <input id="trip-start" type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} />
          </div>
          <div className="app-field">
            <label htmlFor="trip-end">End</label>
            <input id="trip-end" type="date" value={endDate} onChange={(e) => setEndDate(e.target.value)} />
          </div>
        </div>
        <div className="app-field">
          <label htmlFor="trip-mode">Transport</label>
          <select id="trip-mode" value={transportMode} onChange={(e) => setTransportMode(e.target.value)}>
            <option value="car">Car</option>
            <option value="train">Train</option>
            <option value="plane">Plane</option>
            <option value="air">Air</option>
            <option value="sea">Sea</option>
            <option value="rail">Rail</option>
          </select>
        </div>
      </section>

      <section className="animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer home-gauge">
          <h3 className="app-section-title">Predicted air quality</h3>
          <div className="home-gauge__value">{predicted?.aqi ?? '—'}</div>
          {predicted?.nextHour && (
            <p>PM2.5 {predicted.nextHour.pm25} · PM10 {predicted.nextHour.pm10} · NO2 {predicted.nextHour.no2}</p>
          )}
          <p className="app-muted">
            Source: <strong>{predicted?.source ?? '…'}</strong>
            {predicted?.model?.nearestCity && ` · ${predicted.model.nearestCity}`}
          </p>
          <p>{predicted?.quote}</p>
        </div>
      </section>

      <div className="app-actions app-actions--row">
        <CyberButton type="button" variant="primary" onClick={() => save.mutate()} disabled={save.isPending}>
          Save draft
        </CyberButton>
        <CyberButton type="button" variant="secondary" onClick={() => confirm.mutate()} disabled={confirm.isPending}>
          Confirm trip
        </CyberButton>
        <CyberButton type="button" variant="ghost" onClick={() => nav('/trips')}>
          Cancel
        </CyberButton>
      </div>
    </PageFrame>
  );
}
