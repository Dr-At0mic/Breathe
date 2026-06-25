import { useParams, Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { archiveApi } from '../../api/user';
import { CyberBarChart, PageFrame } from '../../components/cyber';

export default function ArchiveJourneyPage() {
  const { id } = useParams<{ id: string }>();
  const { data, isLoading } = useQuery({
    queryKey: ['archive-journey', id],
    queryFn: () => archiveApi.journey(id!),
    enabled: !!id,
  });

  if (isLoading || !data) return <p className="app-loading">Loading journey…</p>;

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

  const exposureBars = (j.pollutantExposure || []).map((p) => ({
    label: p.name,
    value: Math.round(p.progress * 100),
    display: p.value,
  }));

  return (
    <PageFrame title={j.tripTitle || 'Journey'} titleDataText="ARCHIVE" subtitle={`${j.location || ''} · ${j.dates || ''}`}>
      <Link to="/profile" className="app-link">← Back to profile</Link>

      {j.imageUrl && <img src={j.imageUrl} alt="" className="journey-hero" />}

      <section className="animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer home-gauge">
          <div className="home-gauge__value">{j.aqi ?? '—'}</div>
          <p className="app-muted">Eco score {j.ecoScore} · {j.distanceKm} km</p>
          <p>{j.respiratoryInsight}</p>
        </div>
      </section>

      {j.healthImpacts && j.healthImpacts.length > 0 && (
        <section className="cyber-card cyber-chamfer">
          <h3 className="app-section-title">Health impacts</h3>
          <ul>{j.healthImpacts.map((h) => <li key={h.label}><strong>{h.label}:</strong> {h.value}</li>)}</ul>
        </section>
      )}

      {exposureBars.length > 0 && (
        <section className="cyber-card cyber-chamfer">
          <h3 className="app-section-title">Pollutant exposure</h3>
          <CyberBarChart
            orientation="horizontal"
            items={exposureBars.map((b) => ({ label: b.label, value: b.value, display: b.display }))}
            maxValue={100}
          />
        </section>
      )}

      {j.keyLocations && j.keyLocations.length > 0 && (
        <section className="cyber-card cyber-chamfer">
          <h3 className="app-section-title">Key locations</h3>
          {j.keyLocations.map((loc) => (
            <div key={loc.title} className="key-loc">
              {loc.imageUrl && <img src={loc.imageUrl} alt="" width={80} />}
              <div>
                <strong>{loc.title}</strong>
                <p className="app-muted">{loc.subtitle} · AQI {loc.aqi}</p>
              </div>
            </div>
          ))}
        </section>
      )}
    </PageFrame>
  );
}
