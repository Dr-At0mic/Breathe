import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { locationsApi } from '../../api/user';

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
    <div className="stack">
      <h2>Plan ahead</h2>
      <input placeholder="Trip name (optional)" value={tripName} onChange={(e) => setTripName(e.target.value)} />
      <input placeholder="Origin" value={originLabel} onChange={(e) => searchOrigin(e.target.value)} />
      <input placeholder="Destination" value={destination} onChange={(e) => searchDest(e.target.value)} />
      <div className="row-2">
        <input type="date" value={startDate} onChange={(e) => setStartDate(e.target.value)} />
        <input type="date" value={endDate} onChange={(e) => setEndDate(e.target.value)} />
      </div>
      <select value={transportMode} onChange={(e) => setTransportMode(e.target.value)}>
        <option value="car">Car</option>
        <option value="train">Train</option>
        <option value="plane">Plane</option>
      </select>
      <label><input type="checkbox" checked={aqiOpt} onChange={(e) => setAqiOpt(e.target.checked)} /> AQI-optimized routing</label>
      <button type="button" className="primary-btn" onClick={() => create.mutate(false)} disabled={create.isPending || !destination}>Create trip</button>
      <button type="button" className="secondary-btn" onClick={() => create.mutate(true)} disabled={create.isPending || !destination}>Save draft</button>
    </div>
  );
}
