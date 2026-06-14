import { useEffect, useState } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { airQualityApi } from '../../api/airQuality';
import { locationsApi } from '../../api/user';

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

  const { data: predicted } = useQuery({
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

  if (!trip) return <p>Loading draft…</p>;

  return (
    <div className="stack">
      <h2>Edit draft</h2>
      <input value={tripName} onChange={(e) => setTripName(e.target.value)} placeholder="Trip name" />
      <input value={destination} onChange={(e) => setDestination(e.target.value)} placeholder="Destination" />
      <div className="row-2">
        <input type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} />
        <input type="date" value={endDate} onChange={(e) => setEndDate(e.target.value)} />
      </div>
      <select value={transportMode} onChange={(e) => setTransportMode(e.target.value)}>
        <option value="car">Car</option>
        <option value="train">Train</option>
        <option value="plane">Plane</option>
        <option value="air">Air</option>
        <option value="sea">Sea</option>
        <option value="rail">Rail</option>
      </select>

      <section className="card gauge-card">
        <h3>Predicted air quality</h3>
        <div className="aqi-big">{predicted?.aqi ?? '—'}</div>
        {predicted?.nextHour && (
          <p>PM2.5 {predicted.nextHour.pm25} · PM10 {predicted.nextHour.pm10} · NO2 {predicted.nextHour.no2}</p>
        )}
        <p className="muted">
          Source: <strong>{predicted?.source ?? '…'}</strong>
          {predicted?.model?.nearestCity && ` · ${predicted.model.nearestCity}`}
        </p>
        <p>{predicted?.quote}</p>
      </section>

      <button type="button" className="primary-btn" onClick={() => save.mutate()} disabled={save.isPending}>Save draft</button>
      <button type="button" className="secondary-btn" onClick={() => confirm.mutate()} disabled={confirm.isPending}>Confirm trip</button>
      <button type="button" className="secondary-btn" onClick={() => nav('/trips')}>Cancel</button>
    </div>
  );
}
