import { useQuery } from '@tanstack/react-query';
import { airQualityApi } from '../../api/airQuality';
import { useGeo } from '../../context/GeoProvider';

export default function ForecastInsightsPage() {
  const { params } = useGeo();
  const p = params();
  const hourly = useQuery({ queryKey: ['hourly', p], queryFn: () => airQualityApi.hourly(p, 24) });
  const extras = useQuery({ queryKey: ['extras', p], queryFn: () => airQualityApi.forecastExtras(p) });
  const recs = useQuery({ queryKey: ['recs', p], queryFn: () => airQualityApi.recommendations(p) });

  const slots = (hourly.data as { slots?: Array<{ time: string; aqi: number }> })?.slots || [];
  const regional = (extras.data as { regionalComparison?: { peers?: Array<{ direction: string; aqi: number; label?: string }> } })?.regionalComparison;
  const peaks = (extras.data as { peaks?: { bands?: Array<{ label: string; aqi: number }> } })?.peaks;
  const tips = (recs.data as { tips?: string[]; summary?: string }) || {};

  return (
    <div className="stack">
      <h2>Forecast insights</h2>
      <section className="card">
        <h3>Hourly (24h)</h3>
        <div className="hourly-row">
          {slots.map((s) => (
            <div key={s.time} className="hour-slot"><small>{new Date(s.time).getHours()}h</small><strong>{s.aqi}</strong></div>
          ))}
        </div>
      </section>

      {tips.summary && (
        <section className="card">
          <h3>Recommendations</h3>
          <p>{tips.summary}</p>
          <ul>{(tips.tips || []).map((t) => <li key={t}>{t}</li>)}</ul>
        </section>
      )}

      {regional?.peers && regional.peers.length > 0 && (
        <section className="card">
          <h3>Regional comparison</h3>
          <ul>
            {regional.peers.map((peer) => (
              <li key={peer.direction}>{peer.direction}: AQI {peer.aqi} {peer.label ? `(${peer.label})` : ''}</li>
            ))}
          </ul>
        </section>
      )}

      {peaks?.bands && peaks.bands.length > 0 && (
        <section className="card">
          <h3>Peak pollution windows</h3>
          <ul>
            {peaks.bands.map((b) => (
              <li key={b.label}>{b.label}: AQI ~{b.aqi}</li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}
