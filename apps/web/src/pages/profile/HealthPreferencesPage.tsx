import { useState } from 'react';
import { useQuery, useMutation } from '@tanstack/react-query';
import { userApi } from '../../api/user';

export default function HealthPreferencesPage() {
  const { data, refetch } = useQuery({ queryKey: ['health-prefs'], queryFn: () => userApi.getHealthPrefs() });
  const [prefs, setPrefs] = useState(data);
  if (data && !prefs) setPrefs(data);

  const save = useMutation({
    mutationFn: () => userApi.patchHealthPrefs(prefs!),
    onSuccess: () => refetch(),
  });

  if (!prefs) return <p>Loading…</p>;

  const toggle = (k: keyof typeof prefs) => setPrefs({ ...prefs, [k]: !prefs[k] });

  return (
    <div className="stack">
      <h2>Health preferences</h2>
      {(['pollen', 'asthmaFriendly', 'uv', 'pm25', 'auraInsightEnabled'] as const).map((k) => (
        <label key={k} className="toggle-row">
          <input type="checkbox" checked={prefs[k]} onChange={() => toggle(k)} /> {k}
        </label>
      ))}
      <button type="button" className="primary-btn" onClick={() => save.mutate()}>Save</button>
    </div>
  );
}
