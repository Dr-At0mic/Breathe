import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { airQualityApi } from '../../api/airQuality';
import { isDummyDataEnabled } from '../../config/dummyMode';
import { CyberBarChart, PageFrame } from '../../components/cyber';
import { useGeo } from '../../context/GeoProvider';

function sampleSlots<T extends { aqi: number; time?: string; label?: string }>(
  slots: T[],
  count = 7,
): T[] {
  if (slots.length <= count) return slots;
  return Array.from({ length: count }, (_, i) => {
    const idx = Math.round((i / (count - 1)) * (slots.length - 1));
    return slots[idx];
  });
}

function formatHourLabel(time: string) {
  const d = new Date(time);
  if (Number.isNaN(d.getTime())) return time;
  const h = d.getHours();
  const suffix = h >= 12 ? 'p' : 'a';
  const hour12 = h % 12 || 12;
  return `${hour12}${suffix}`;
}

export default function ForecastInsightsPage() {
  const { params } = useGeo();
  const p = params();
  const [range, setRange] = useState<'7d' | '24h'>('7d');

  const bundle = useQuery({
    queryKey: ['home-bundle', 'forecast', isDummyDataEnabled ? 'dummy' : p.lat, p.lon],
    queryFn: () => airQualityApi.homeBundle(p),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const hourly = useQuery({
    queryKey: ['hourly', p],
    queryFn: () => airQualityApi.hourly(p, 24),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const daily = useQuery({
    queryKey: ['daily', p],
    queryFn: () => {
      const end = new Date();
      const start = new Date();
      start.setDate(end.getDate() - 6);
      return airQualityApi.daily(
        p,
        start.toISOString().slice(0, 10),
        end.toISOString().slice(0, 10),
      );
    },
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const extras = useQuery({
    queryKey: ['extras', p],
    queryFn: () => airQualityApi.forecastExtras(p),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const recs = useQuery({
    queryKey: ['recs', p],
    queryFn: () => airQualityApi.recommendations(p),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const composition = useQuery({
    queryKey: ['composition', p],
    queryFn: () => airQualityApi.composition(p),
    enabled: isDummyDataEnabled || (p.lat != null && p.lon != null),
  });

  const trendBars = useMemo(() => {
    if (range === '7d') {
      const days = (daily.data as { days?: Array<{ date: string; aqi: number }> })?.days ?? [];
      const slice = days.slice(0, 7);
      return slice.map((d) => ({
        label: new Date(d.date).toLocaleDateString(undefined, { weekday: 'short' }),
        value: d.aqi,
      }));
    }
    const slots = (hourly.data as { slots?: Array<{ time: string; aqi: number }> })?.slots ?? [];
    return sampleSlots(slots).map((s) => ({
      label: formatHourLabel(s.time),
      value: s.aqi,
    }));
  }, [range, daily.data, hourly.data]);

  const regional = (extras.data as {
    regionalComparison?: { peers?: Array<{ direction: string; aqi: number; label?: string }> };
  })?.regionalComparison;

  const peaks = (extras.data as {
    peaks?: { bands?: Array<{ label: string; aqi: number }> };
  })?.peaks;

  const tips = (recs.data as { tips?: string[]; summary?: string }) || {};
  const current = bundle.data?.current;
  const comp = composition.data as Record<string, { value?: string; progress?: number; unit?: string }> | undefined;

  const compositionBars = comp
    ? Object.entries(comp).map(([k, v]) => ({
        label: k.toUpperCase(),
        value: Math.round((v.progress ?? 0.5) * 100),
        display: v.value ? `${v.value}${v.unit ? ` ${v.unit}` : ''}` : undefined,
      }))
    : [];

  const loading = bundle.isLoading || hourly.isLoading;

  if (loading) return <p className="app-loading">Loading forecast data…</p>;

  return (
    <PageFrame
      title="Forecast Insights"
      titleDataText="FORECAST"
      subtitle="Pollution trends, peak windows, and regional comparison"
    >
      {current && (
        <section className="animated-border cyber-chamfer">
          <div className="cyber-card cyber-chamfer home-gauge">
            <div className="home-gauge__value">{current.aqi}</div>
            <div className="home-gauge__level">{current.aqiLevel}</div>
            <p className="home-gauge__copy">{current.narrative}</p>
            <Link to="/home/metrics" className="app-link">Full metrics breakdown →</Link>
          </div>
        </section>
      )}

      <div className="app-grid-2 app-grid-2--wide-left">
        <section className="cyber-card cyber-chamfer">
          <h2 className="app-section-title">Pollution trends</h2>
          <div className="app-tabs">
            <button type="button" className={range === '24h' ? 'active' : ''} onClick={() => setRange('24h')}>
              24 hours
            </button>
            <button type="button" className={range === '7d' ? 'active' : ''} onClick={() => setRange('7d')}>
              7 days
            </button>
          </div>
          <CyberBarChart items={trendBars} valueSuffix="" />
        </section>

        <section className="cyber-card cyber-chamfer">
          <h2 className="app-section-title">Peak pollution windows</h2>
          <CyberBarChart
            items={(peaks?.bands ?? []).map((b) => ({ label: b.label, value: b.aqi }))}
            orientation="horizontal"
          />
          {!peaks?.bands?.length && <p className="app-muted">Peak data unavailable.</p>}
        </section>
      </div>

      {compositionBars.length > 0 && (
        <section className="cyber-card cyber-chamfer">
          <h2 className="app-section-title">Pollutant composition</h2>
          <CyberBarChart items={compositionBars} orientation="horizontal" valueSuffix="%" />
        </section>
      )}

      {regional?.peers && regional.peers.length > 0 && (
        <section className="cyber-card cyber-chamfer">
          <h2 className="app-section-title">Regional comparison</h2>
          <CyberBarChart
            items={regional.peers.map((peer) => ({
              label: peer.label || peer.direction,
              value: peer.aqi,
            }))}
            orientation="horizontal"
          />
        </section>
      )}

      {tips.summary && (
        <section className="cyber-card cyber-chamfer">
          <h2 className="app-section-title">Health guidance</h2>
          <p>{tips.summary}</p>
          <ul className="app-muted">
            {(tips.tips || []).map((t) => <li key={t}>{t}</li>)}
          </ul>
        </section>
      )}
    </PageFrame>
  );
}
