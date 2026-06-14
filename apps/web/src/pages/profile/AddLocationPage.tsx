import { useState } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { locationsApi } from '../../api/user';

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
    <div className="stack">
      <Link to="/profile/locations" className="muted">← Back</Link>
      <h2>Add saved location</h2>
      <input placeholder="Search place" value={query} onChange={(e) => search(e.target.value)} />
      <input placeholder="Custom title (optional)" value={title} onChange={(e) => setTitle(e.target.value)} />
      <select value={label} onChange={(e) => setLabel(e.target.value)}>
        <option value="custom">Custom</option>
        <option value="home">Home</option>
        <option value="work">Work</option>
        <option value="gym">Gym</option>
        <option value="family">Family</option>
      </select>
      <ul className="card-list">
        {results.map((hit) => (
          <li key={hit.placeId} className="card">
            <strong>{hit.displayName}</strong>
            <button type="button" className="primary-btn" onClick={() => save.mutate(hit)} disabled={save.isPending}>
              Save
            </button>
          </li>
        ))}
      </ul>
    </div>
  );
}
