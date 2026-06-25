import { useState } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { locationsApi } from '../../api/user';
import { CyberButton, PageFrame } from '../../components/cyber';

export default function AddLocationPage() {
  const nav = useNavigate();
  const [query, setQuery] = useState('');
  const [results, setResults] = useState<Array<{ displayName: string; placeId: string; lat: number; lon: number }>>([]);
  const [title, setTitle] = useState('');
  const [label, setLabel] = useState('custom');

  const search = async (q: string) => {
    setQuery(q);
    if (q.length < 2) { setResults([]); return; }
    const r = await locationsApi.search(q) as { results?: typeof results };
    setResults(r.results || []);
  };

  const save = useMutation({
    mutationFn: (hit: (typeof results)[0]) => locationsApi.add({
      title: title || hit.displayName,
      address: hit.displayName,
      placeId: hit.placeId,
      lat: hit.lat,
      lon: hit.lon,
      label,
      icon: label === 'home' ? 'home' : label === 'work' ? 'work' : 'favorite',
    }),
    onSuccess: () => nav('/profile/locations'),
  });

  return (
    <PageFrame title="Add Location" titleDataText="ADD LOC" subtitle="Search and save a place to your grid">
      <Link to="/profile/locations" className="app-link">← Back to locations</Link>

      <section className="cyber-card cyber-chamfer app-stack">
        <div className="app-field">
          <label htmlFor="place-search">Search place</label>
          <input id="place-search" placeholder="City, address, landmark…" value={query} onChange={(e) => search(e.target.value)} />
        </div>
        <div className="app-field">
          <label htmlFor="place-title">Custom title (optional)</label>
          <input id="place-title" value={title} onChange={(e) => setTitle(e.target.value)} />
        </div>
        <div className="app-field">
          <label htmlFor="place-label">Label</label>
          <select id="place-label" value={label} onChange={(e) => setLabel(e.target.value)}>
            <option value="custom">Custom</option>
            <option value="home">Home</option>
            <option value="work">Work</option>
            <option value="gym">Gym</option>
            <option value="family">Family</option>
          </select>
        </div>
      </section>

      <ul className="card-list app-stack">
        {results.map((hit) => (
          <li key={hit.placeId} className="cyber-card cyber-chamfer row-between">
            <div>
              <strong>{hit.displayName}</strong>
              <p className="app-muted">{hit.lat.toFixed(4)}, {hit.lon.toFixed(4)}</p>
            </div>
            <CyberButton type="button" variant="primary" fullWidth={false} onClick={() => save.mutate(hit)} disabled={save.isPending}>
              Save
            </CyberButton>
          </li>
        ))}
      </ul>
    </PageFrame>
  );
}
