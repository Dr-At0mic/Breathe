import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { locationsApi } from '../../api/user';
import { CyberButton, PageFrame } from '../../components/cyber';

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
    <PageFrame title="Locations" titleDataText="LOCATIONS" subtitle="Saved places for home and trip defaults">
      <div className="row-between">
        <div className="app-field" style={{ flex: 1 }}>
          <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Search saved places" />
        </div>
        <Link to="/profile/locations/add" className="secondary-btn" style={{ textDecoration: 'none', alignSelf: 'flex-end' }}>
          Add
        </Link>
      </div>

      {locations.length === 0 ? (
        <p className="app-muted">No saved places yet.</p>
      ) : (
        <ul className="card-list app-stack">
          {locations.map((loc) => (
            <li key={loc.id} className="cyber-card cyber-chamfer">
              <strong>{loc.name || loc.label}</strong>
              <p className="app-muted">{loc.lat.toFixed(4)}, {loc.lon.toFixed(4)}</p>
              <div className="row-actions">
                {loc.isPrimary ? (
                  <span className="badge">Primary</span>
                ) : (
                  <CyberButton type="button" variant="ghost" fullWidth={false} onClick={() => setPrimary.mutate(loc.id)}>
                    Set primary
                  </CyberButton>
                )}
                <CyberButton type="button" variant="ghost" fullWidth={false} onClick={() => remove.mutate(loc.id)}>
                  Remove
                </CyberButton>
              </div>
            </li>
          ))}
        </ul>
      )}
    </PageFrame>
  );
}
