import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { locationsApi } from '../../api/user';

export default function SavedLocationsPage() {
  const [search, setSearch] = useState('');
  const { data, refetch } = useQuery({
    queryKey: ['saved-locations', search],
    queryFn: () => locationsApi.listSaved(search || undefined),
  });

  const setPrimary = useMutation({
    mutationFn: (id: string) => locationsApi.setPrimary(id),
    onSuccess: () => refetch(),
  });

  const remove = useMutation({
    mutationFn: (id: string) => locationsApi.remove(id),
    onSuccess: () => refetch(),
  });

  const locations = data?.locations ?? [];

  return (
    <div className="stack">
      <div className="row-between">
        <h2>Saved locations</h2>
        <Link to="/profile/locations/add" className="secondary-btn">Add location</Link>
      </div>
      <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search saved places" />
      {locations.length === 0 ? (
        <p className="muted">No saved places yet.</p>
      ) : (
        <ul className="card-list">
          {locations.map((loc) => (
            <li key={loc.id} className="card">
              <strong>{loc.name || loc.label}</strong>
              <p className="muted">{loc.lat.toFixed(4)}, {loc.lon.toFixed(4)}</p>
              <div className="row-actions">
                {loc.isPrimary ? (
                  <span className="badge">Primary</span>
                ) : (
                  <button type="button" className="secondary-btn" onClick={() => setPrimary.mutate(loc.id)}>Set primary</button>
                )}
                <button type="button" className="secondary-btn" onClick={() => remove.mutate(loc.id)}>Remove</button>
              </div>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
