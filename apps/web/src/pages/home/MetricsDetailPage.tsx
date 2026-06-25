import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { airQualityApi } from '../../api/airQuality';
import { isDummyDataEnabled } from '../../config/dummyMode';
import { PageFrame } from '../../components/cyber';
import { useGeo } from '../../context/GeoProvider';

const METRIC_ORDER = ['pm25', 'pm10', 'o3', 'no2', 'so2', 'co', 'temperature', 'humidity', 'windSpeed'];

function labelFor(key: string) {
  const map: Record<string, string> = {
    pm25: 'PM2.5',
    pm10: 'PM10',
    o3: 'Ozone',
    no2: 'NO₂',
    so2: 'SO₂',
    co: 'CO',
    temperature: 'Temperature',
    humidity: 'Humidity',
    windSpeed: 'Wind speed',
    windDirectionDegrees: 'Wind direction',
  };
  return map[key] || key;
}

function sectionFor(key: string) {
  if (['pm25', 'pm10', 'o3', 'no2', 'so2', 'co'].includes(key)) return 'Pollutants';
  if (['temperature', 'humidity', 'windSpeed', 'windDirectionDegrees'].includes(key)) return 'Conditions';
  return 'Other';
}

export default function MetricsDetailPage() {
  const { params } = useGeo();
  const p = params();

  const { data, isLoading, error } = useQuery({
    queryKey: ['home-bundle', 'metrics', isDummyDataEnabled ? 'dummy' : p.lat, p.lon],
    queryFn: () => airQualityApi.homeBundle(p),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  if (isLoading) return <p className="app-loading">Loading metrics…</p>;
  if (error || !data) return <p className="app-error">Failed to load metrics.</p>;

  const metrics = data.current.metrics || {};
  const entries = Object.entries(metrics).sort(([a], [b]) => {
    const ia = METRIC_ORDER.indexOf(a);
    const ib = METRIC_ORDER.indexOf(b);
    return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
  });

  const groups = entries.reduce<Record<string, typeof entries>>((acc, entry) => {
    const section = sectionFor(entry[0]);
    if (!acc[section]) acc[section] = [];
    acc[section].push(entry);
    return acc;
  }, {});

  const sectionOrder = ['Pollutants', 'Conditions', 'Other'];

  return (
    <PageFrame
      title="Air Metrics"
      titleDataText="METRICS"
      subtitle="Full pollutant and environmental breakdown"
    >
      <p className="app-muted">
        <Link to="/home" className="app-link">← Back to home</Link>
      </p>

      <section className="animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer home-gauge">
          <div className="home-gauge__value">{data.current.aqi}</div>
          <div className="home-gauge__level">{data.current.aqiLevel}</div>
        </div>
      </section>

      {sectionOrder.map((section) => {
        const items = groups[section];
        if (!items?.length) return null;
        return (
          <section key={section} className="cyber-card cyber-chamfer">
            <h2 className="app-section-title">{section}</h2>
            {items.map(([key, val]) => {
              const m = val as { value: number; unit?: string };
              const max = key.includes('pm') ? 150 : key === 'temperature' ? 45 : 100;
              const pct = Math.min(100, Math.max(8, (m.value / max) * 100));
              const unit = m.unit ? ` ${m.unit}` : '';
              return (
                <div key={key} className="metric-detail-row">
                  <span>{labelFor(key)}</span>
                  <strong>{m.value}{unit}</strong>
                  <div className="metric-detail-bar">
                    <div style={{ width: `${pct}%` }} />
                  </div>
                </div>
              );
            })}
          </section>
        );
      })}

      <Link to="/home/forecast" className="app-link">View forecast charts →</Link>
    </PageFrame>
  );
}
