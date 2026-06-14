import { useQuery } from '@tanstack/react-query';
import {
  Bar, BarChart, CartesianGrid, Legend, ResponsiveContainer, Tooltip, XAxis, YAxis,
  PieChart, Pie, Cell,
} from 'recharts';
import AdminLayout from '../components/AdminLayout';
import { adminApi } from '../api';
import './dashboard.css';

const COLORS = ['#1c6d25', '#00649b', '#4b626e', '#9df197', '#a83836', '#747c7e'];

function project(lat: number, lon: number, w: number, h: number) {
  // Simple equirectangular projection centered on India
  const x = ((lon - 68) / (97 - 68)) * w;
  const y = ((35 - lat) / (35 - 8)) * h;
  return { x, y };
}

function SpatialGraph({ nodes, links }: { nodes: Array<{ id: number; name: string; lat: number; lon: number }>; links: Array<{ source: number; target: number; weight: number }> }) {
  const W = 720, H = 480, R = 8;
  const pos = nodes.map((n) => ({ ...n, ...project(n.lat, n.lon, W, H) }));

  return (
    <svg viewBox={`0 0 ${W} ${H}`} className="graph-svg">
      <rect width={W} height={H} fill="#f0f4f6" rx="8" />
      {links.map((l, i) => {
        const a = pos[l.source];
        const b = pos[l.target];
        if (!a || !b) return null;
        return <line key={i} x1={a.x} y1={a.y} x2={b.x} y2={b.y} stroke="#1c6d25" strokeOpacity={Math.min(0.8, l.weight)} strokeWidth={1 + l.weight * 2} />;
      })}
      {pos.map((n) => (
        <g key={n.id}>
          <circle cx={n.x} cy={n.y} r={R} fill="#1c6d25" />
          <text x={n.x + 10} y={n.y + 4} fontSize="10" fill="#2c3436">{n.name}</text>
        </g>
      ))}
    </svg>
  );
}

export default function DashboardPage() {
  const graph = useQuery({ queryKey: ['graph'], queryFn: adminApi.graph });
  const forecast = useQuery({ queryKey: ['forecast'], queryFn: adminApi.forecast, refetchInterval: 300_000 });
  const accuracy = useQuery({ queryKey: ['live-acc'], queryFn: adminApi.liveAccuracy, refetchInterval: 600_000 });
  const composition = useQuery({ queryKey: ['composition'], queryFn: () => adminApi.composition() });
  const health = useQuery({ queryKey: ['ml-health'], queryFn: adminApi.health });

  const preds = (forecast.data?.predictions || []) as Array<{ city: string; pm25: number; pm10: number; no2: number; us_aqi: number }>;
  const pollutantBars = preds.slice(0, 12).map((p) => ({ city: p.city.slice(0, 8), PM25: p.pm25, PM10: p.pm10, NO2: p.no2 }));

  const comp = composition.data as Record<string, { value?: string; progress?: number }> | undefined;
  const sources = comp ? [
    { name: 'PM2.5', value: parseFloat(comp.pm25?.value || '0') || preds[0]?.pm25 || 0 },
    { name: 'PM10', value: parseFloat(comp.pm10?.value || '0') || preds[0]?.pm10 || 0 },
    { name: 'NO2 (model avg)', value: preds.reduce((a, p) => a + p.no2, 0) / Math.max(preds.length, 1) },
    { name: 'Humidity', value: parseFloat(comp.humidity?.value || '0') || 0 },
  ] : [];

  const acc = accuracy.data as {
    vs_current?: Record<string, { mae?: number; rmse?: number; r2?: number; mape_pct?: number }>;
    window_end?: string;
    actual_current_hour?: string;
    model_predicts_for_hour?: string;
    note?: string;
  } | undefined;

  return (
    <AdminLayout>
      <p className="sub">
        ML status:{' '}
        <strong>
          {health.data?.status === 'ok'
            ? `Model ${health.data.model_version}`
            : 'ML offline'}
        </strong>
      </p>
      <section className="panel">
        <h2>Spatial graph (29 cities)</h2>
        <p className="sub">GCN city graph — edges within 1500 km + k-NN (matches training)</p>
        {graph.data ? <SpatialGraph nodes={graph.data.nodes} links={graph.data.links} /> : <p>Loading graph…</p>}
      </section>

      <div className="row-2">
        <section className="panel">
          <h2>Pollution sources (composition)</h2>
          <p className="sub">Live pollutant breakdown — Delhi reference + model city averages</p>
          <ResponsiveContainer width="100%" height={260}>
            <PieChart>
              <Pie data={sources} dataKey="value" nameKey="name" cx="50%" cy="50%" outerRadius={90} label>
                {sources.map((_, i) => <Cell key={i} fill={COLORS[i % COLORS.length]} />)}
              </Pie>
              <Tooltip />
              <Legend />
            </PieChart>
          </ResponsiveContainer>
        </section>

        <section className="panel">
          <h2>Live model forecasts (top cities)</h2>
          <ResponsiveContainer width="100%" height={260}>
            <BarChart data={pollutantBars}>
              <CartesianGrid strokeDasharray="3 3" />
              <XAxis dataKey="city" tick={{ fontSize: 10 }} />
              <YAxis />
              <Tooltip />
              <Legend />
              <Bar dataKey="PM25" fill="#1c6d25" />
              <Bar dataKey="PM10" fill="#00649b" />
              <Bar dataKey="NO2" fill="#4b626e" />
            </BarChart>
          </ResponsiveContainer>
        </section>
      </div>

      <section className="panel accent">
        <h2>Live accuracy — 2h-lag input vs current Open-Meteo</h2>
        <p className="sub">{acc?.note}</p>
        <p>Window ends: <strong>{acc?.window_end}</strong> → predicts <strong>{acc?.model_predicts_for_hour}</strong> → compared to current <strong>{acc?.actual_current_hour}</strong></p>
        <p className="disclaimer">Not from the training dataset — live Open-Meteo only.</p>
        <table className="acc-table">
          <thead><tr><th>Pollutant</th><th>MAE</th><th>RMSE</th><th>R²</th><th>MAPE %</th></tr></thead>
          <tbody>
            {(['PM2.5', 'PM10', 'NO2'] as const).map((k) => {
              const m = acc?.vs_current?.[k] as { n?: number; mae?: number; rmse?: number; r2?: number; mape_pct?: number } | undefined;
              if (!m?.n) return null;
              return (
                <tr key={k}>
                  <td>{k}</td>
                  <td>{m.mae?.toFixed(2)}</td>
                  <td>{m.rmse?.toFixed(2)}</td>
                  <td>{m.r2?.toFixed(3)}</td>
                  <td>{m.mape_pct?.toFixed(1)}</td>
                </tr>
              );
            })}
            {(acc as { vs_current_overall?: { mae?: number; rmse?: number; r2?: number; mape_pct?: number; n?: number } })?.vs_current_overall?.n ? (
              <tr className="total-row">
                <td>ALL</td>
                <td>{(acc as { vs_current_overall: { mae: number } }).vs_current_overall.mae.toFixed(2)}</td>
                <td>{(acc as { vs_current_overall: { rmse: number } }).vs_current_overall.rmse.toFixed(2)}</td>
                <td>{(acc as { vs_current_overall: { r2: number } }).vs_current_overall.r2.toFixed(3)}</td>
                <td>{(acc as { vs_current_overall: { mape_pct: number } }).vs_current_overall.mape_pct.toFixed(1)}</td>
              </tr>
            ) : null}
          </tbody>
        </table>
      </section>
    </AdminLayout>
  );
}
