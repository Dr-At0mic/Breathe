import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import { airQualityApi } from '../../api/airQuality';
import { useGeo } from '../../context/GeoProvider';

export default function HomePage() {
  const { lat, lon, params } = useGeo();
  const { data, isLoading, error, refetch } = useQuery({
    queryKey: ['home-bundle', lat, lon],
    queryFn: () => airQualityApi.homeBundle(params()),
    enabled: lat != null && lon != null,
    refetchInterval: 300_000,
  });

  if (isLoading) return <p className="loading">Loading air quality…</p>;
  if (error || !data) return <p className="err">Failed to load. <button onClick={() => refetch()}>Retry</button></p>;

  const c = data.current;
  const rec = data.recommendations as { structured?: { header?: string; content?: string } };

  return (
    <div className="stack">
      <section className="card gauge-card">
        <div className="aqi-big">{c.aqi}</div>
        <div className="aqi-level">{c.aqiLevel}</div>
        <p>{data.homeCopy?.summaryUnderAqi || c.narrative}</p>
        {c.insights?.source === 'aura_off' && <p className="badge-warn">Aura insights off — enable in Health Preferences</p>}
      </section>

      <section className="card">
        <h3>Key metrics</h3>
        <div className="metric-grid">
          {Object.entries(c.metrics || {}).slice(0, 4).map(([k, v]) => (
            <div key={k} className="metric"><span>{k}</span><strong>{(v as { value: number }).value}</strong></div>
          ))}
        </div>
        <Link to="/home/forecast" className="link-btn">View details</Link>
      </section>

      <section className="card">
        <h3>24h forecast</h3>
        <div className="hourly-row">
          {(data.hourly?.slots || []).slice(0, 8).map((s) => (
            <div key={s.time} className="hour-slot"><small>{new Date(s.time).getHours()}h</small><strong>{s.aqi}</strong></div>
          ))}
        </div>
        <Link to="/home/forecast" className="link-btn">Full forecast insights</Link>
      </section>

      <section className="card health-card">
        <h3>Health recommendation</h3>
        <p>{rec?.structured?.content || c.insights?.summary}</p>
        <small>Source: {c.insights?.source}</small>
      </section>
    </div>
  );
}
