import { useState } from 'react';
import { useQuery, useMutation } from '@tanstack/react-query';
import { userApi } from '../../api/user';
import { CyberButton, PageFrame } from '../../components/cyber';

const LABELS: Record<string, string> = {
  pollen: 'Pollen sensitivity',
  asthmaFriendly: 'Asthma-friendly routes',
  uv: 'UV exposure',
  pm25: 'PM2.5 alerts',
  auraInsightEnabled: 'Aura AI insights',
};

export default function HealthPreferencesPage() {
  const { data, refetch } = useQuery({ queryKey: ['health-prefs'], queryFn: () => userApi.getHealthPrefs() });
  const [prefs, setPrefs] = useState(data);
  if (data && !prefs) setPrefs(data);

  const save = useMutation({
    mutationFn: () => userApi.patchHealthPrefs(prefs!),
    onSuccess: () => refetch(),
  });

  if (!prefs) return <p className="app-loading">Loading…</p>;

  const toggle = (k: keyof typeof prefs) => setPrefs({ ...prefs, [k]: !prefs[k] });

  return (
    <PageFrame title="Health Prefs" titleDataText="HEALTH" subtitle="Personalize alerts and insight sensitivity">
      <section className="cyber-card cyber-chamfer app-stack">
        {(['pollen', 'asthmaFriendly', 'uv', 'pm25', 'auraInsightEnabled'] as const).map((k) => (
          <label key={k} className="toggle-row app-muted">
            <input type="checkbox" checked={prefs[k]} onChange={() => toggle(k)} />
            {LABELS[k] || k}
          </label>
        ))}
        <CyberButton type="button" variant="primary" onClick={() => save.mutate()} disabled={save.isPending}>
          Save preferences
        </CyberButton>
      </section>
    </PageFrame>
  );
}
