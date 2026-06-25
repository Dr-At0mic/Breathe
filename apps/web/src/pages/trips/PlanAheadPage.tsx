import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { locationsApi } from '../../api/user';
import { CyberButton, PageFrame } from '../../components/cyber';

export default function PlanAheadPage() {
  const nav = useNavigate();
  const [destination, setDestination] = useState('');
  const [originLabel, setOriginLabel] = useState('');
  const [tripName, setTripName] = useState('');
  const [transportMode, setTransportMode] = useState('car');
  const [aqiOpt, setAqiOpt] = useState(true);
  const [placeId, setPlaceId] = useState<string | undefined>();
  const [originPlaceId, setOriginPlaceId] = useState<string | undefined>();
  const [lat, setLat] = useState<number | undefined>();
  const [lon, setLon] = useState<number | undefined>();
  const [originLat, setOriginLat] = useState<number | undefined>();
  const [originLon, setOriginLon] = useState<number | undefined>();
  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');

  const create = useMutation({
    mutationFn: (draft: boolean) => draft
      ? tripsApi.createDraft(body())
      : tripsApi.create(body()),
    onSuccess: () => nav('/trips'),
  });

  const body = () => ({
    destination,
    tripName: tripName || undefined,
    placeId,
    originPlaceId,
    originLabel: originLabel || undefined,
    transportMode,
    aqiOptimizationEnabled: aqiOpt,
    startDate: startDate || undefined,
    endDate: endDate || undefined,
    ...(lat != null && lon != null ? { lat, lon } : {}),
    ...(originLat != null && originLon != null ? { originLat, originLon } : {}),
  });

  const searchDest = async (q: string) => {
    setDestination(q);
    if (q.length < 2) return;
    const r = await locationsApi.search(q) as { results?: Array<{ displayName: string; placeId: string; lat: number; lon: number }> };
    const first = r.results?.[0];
    if (first) {
      setPlaceId(first.placeId);
      setLat(first.lat);
      setLon(first.lon);
    }
  };

  const searchOrigin = async (q: string) => {
    setOriginLabel(q);
    if (q.length < 2) return;
    const r = await locationsApi.search(q) as { results?: Array<{ displayName: string; placeId: string; lat: number; lon: number }> };
    const first = r.results?.[0];
    if (first) {
      setOriginPlaceId(first.placeId);
      setOriginLat(first.lat);
      setOriginLon(first.lon);
    }
  };

  return (
    <PageFrame title="Plan Ahead" titleDataText="PLAN" subtitle="Configure origin, destination, and travel window">
      <section className="cyber-card cyber-chamfer app-stack">
        <div className="app-field">
          <label htmlFor="tripName">Trip name (optional)</label>
          <input id="tripName" value={tripName} onChange={(e) => setTripName(e.target.value)} />
        </div>
        <div className="app-field">
          <label htmlFor="origin">Origin</label>
          <input id="origin" value={originLabel} onChange={(e) => searchOrigin(e.target.value)} />
        </div>
        <div className="app-field">
          <label htmlFor="destination">Destination</label>
          <input id="destination" value={destination} onChange={(e) => searchDest(e.target.value)} required />
        </div>
        <div className="row-2">
          <div className="app-field">
            <label htmlFor="start">Start</label>
            <input id="start" type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} />
          </div>
          <div className="app-field">
            <label htmlFor="end">End</label>
            <input id="end" type="date" value={endDate} onChange={(e) => setEndDate(e.target.value)} />
          </div>
        </div>
        <div className="app-field">
          <label htmlFor="mode">Transport</label>
          <select id="mode" value={transportMode} onChange={(e) => setTransportMode(e.target.value)}>
            <option value="car">Car</option>
            <option value="train">Train</option>
            <option value="plane">Plane</option>
          </select>
        </div>
        <label className="toggle-row app-muted">
          <input type="checkbox" checked={aqiOpt} onChange={(e) => setAqiOpt(e.target.checked)} />
          AQI-optimized routing
        </label>
        <div className="app-actions">
          <CyberButton type="button" variant="primary" onClick={() => create.mutate(false)} disabled={create.isPending || !destination}>
            Create trip
          </CyberButton>
          <CyberButton type="button" variant="ghost" onClick={() => create.mutate(true)} disabled={create.isPending || !destination}>
            Save draft
          </CyberButton>
        </div>
      </section>
    </PageFrame>
  );
}
