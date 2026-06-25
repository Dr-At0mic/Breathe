import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import { airQualityApi } from '../../api/airQuality';
import { isDummyDataEnabled } from '../../config/dummyMode';
import { useGeo } from '../../context/GeoProvider';
import '../../styles/home.css';

export default function HomePage() {
  const { lat, lon, params, label } = useGeo();
  const { data, isLoading, error, refetch } = useQuery({
    queryKey: ['home-bundle', isDummyDataEnabled ? 'dummy' : lat, lon],
    queryFn: () => airQualityApi.homeBundle(params()),
    enabled: isDummyDataEnabled || (lat != null && lon != null),
    refetchInterval: isDummyDataEnabled ? false : 300_000,
  });

  if (isLoading) return <p className="home-loading">Loading air quality…</p>;
  if (error || !data) {
    return (
      <p className="home-error">
        Failed to load.
        <button type="button" onClick={() => refetch()}>Retry</button>
      </p>
    );
  }

  const c = data.current;
  const rec = data.recommendations as { structured?: { header?: string; content?: string } };

  return (
    <div className="home-page">
      <header className="home-page__header">
        <h1 className="cyber-hero-title cyber-glitch" data-text="AIR STATUS">
          Air Status
        </h1>
        <p>
          <span className="cyber-typewriter">
            {`Sector ${label} — live particulate telemetry online`}
          </span>
        </p>
      </header>

      <section className="animated-border cyber-chamfer home-grid-section">
        <div className="cyber-card cyber-chamfer home-gauge">
          <div className="home-gauge__value">{c.aqi}</div>
          <div className="home-gauge__level">{c.aqiLevel}</div>
          <p className="home-gauge__copy">
            {data.homeCopy?.summaryUnderAqi || c.narrative}
          </p>
          {c.insights?.source === 'aura_off' && (
            <p className="home-badge-warn">
              Aura insights off — enable in Health Preferences
            </p>
          )}
        </div>
      </section>

      <section className="cyber-card cyber-chamfer">
        <h2 className="home-section-title">Key metrics</h2>
        <div className="home-metric-grid">
          {Object.entries(c.metrics || {}).slice(0, 4).map(([k, v]) => (
            <div key={k} className="home-metric">
              <span>{k}</span>
              <strong>{(v as { value: number }).value}</strong>
            </div>
          ))}
        </div>
        <Link to="/home/metrics" className="home-link">View detailed breakdown →</Link>
      </section>

      <section className="cyber-card cyber-chamfer">
        <h2 className="home-section-title">24h forecast</h2>
        <div className="home-hourly">
          {(data.hourly?.slots || []).slice(0, 8).map((s) => (
            <div key={s.time} className="home-hour-slot">
              <small>{new Date(s.time).getHours()}h</small>
              <strong>{s.aqi}</strong>
            </div>
          ))}
        </div>
        <Link to="/home/forecast" className="home-link">Full forecast insights & charts →</Link>
      </section>

      <section className="cyber-card cyber-chamfer home-health">
        <h2 className="home-section-title">Health recommendation</h2>
        <p>{rec?.structured?.content || c.insights?.summary}</p>
        <small>Source: {c.insights?.source}</small>
      </section>
    </div>
  );
}
