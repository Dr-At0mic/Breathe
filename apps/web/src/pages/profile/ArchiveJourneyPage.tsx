import { useParams, Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { archiveApi } from '../../api/user';

export default function ArchiveJourneyPage() {
  const { id } = useParams<{ id: string }>();
  const { data, isLoading } = useQuery({
    queryKey: ['archive-journey', id],
    queryFn: () => archiveApi.journey(id!),
    enabled: !!id,
  });

  if (isLoading || !data) return <p>Loading journey…</p>;

  const j = data as {
    tripTitle?: string;
    location?: string;
    dates?: string;
    aqi?: number;
    ecoScore?: number;
    distanceKm?: number;
    respiratoryInsight?: string;
    imageUrl?: string;
    healthImpacts?: Array<{ label: string; value: string }>;
    pollutantExposure?: Array<{ name: string; value: string; progress: number }>;
    keyLocations?: Array<{ title: string; subtitle: string; aqi: number; imageUrl?: string }>;
  };

  return (
    <div className="stack">
      <Link to="/profile" className="muted">← Back to profile</Link>
      {j.imageUrl && <img src={j.imageUrl} alt="" className="journey-hero" />}
      <h2>{j.tripTitle}</h2>
      <p>{j.location} · {j.dates}</p>
      <section className="card">
        <p>AQI {j.aqi} · Eco score {j.ecoScore} · {j.distanceKm} km</p>
        <p>{j.respiratoryInsight}</p>
      </section>

      {j.healthImpacts && j.healthImpacts.length > 0 && (
        <section className="card">
          <h3>Health impacts</h3>
          <ul>{j.healthImpacts.map((h) => <li key={h.label}><strong>{h.label}:</strong> {h.value}</li>)}</ul>
        </section>
      )}

      {j.pollutantExposure && j.pollutantExposure.length > 0 && (
        <section className="card">
          <h3>Pollutant exposure</h3>
          {j.pollutantExposure.map((p) => (
            <div key={p.name} className="exposure-row">
              <span>{p.name}</span>
              <span>{p.value}</span>
              <div className="progress-bar"><div style={{ width: `${Math.round(p.progress * 100)}%` }} /></div>
            </div>
          ))}
        </section>
      )}

      {j.keyLocations && j.keyLocations.length > 0 && (
        <section className="card">
          <h3>Key locations</h3>
          {j.keyLocations.map((loc) => (
            <div key={loc.title} className="key-loc">
              {loc.imageUrl && <img src={loc.imageUrl} alt="" width={80} />}
              <div>
                <strong>{loc.title}</strong>
                <p className="muted">{loc.subtitle} · AQI {loc.aqi}</p>
              </div>
            </div>
          ))}
        </section>
      )}
    </div>
  );
}
