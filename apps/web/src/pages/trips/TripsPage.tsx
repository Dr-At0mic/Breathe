import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { PageFrame } from '../../components/cyber';

export default function TripsPage() {
  const [tab, setTab] = useState<'upcoming' | 'drafts'>('upcoming');
  const upcoming = useQuery({ queryKey: ['trips-upcoming'], queryFn: () => tripsApi.listUpcoming() });
  const drafts = useQuery({ queryKey: ['trips-drafts'], queryFn: () => tripsApi.listDrafts() });
  const list = tab === 'upcoming' ? upcoming.data : drafts.data;

  return (
    <PageFrame title="Trips" titleDataText="TRIPS" subtitle="Upcoming journeys and saved drafts">
      <div className="app-tabs">
        <button type="button" className={tab === 'upcoming' ? 'active' : ''} onClick={() => setTab('upcoming')}>Upcoming</button>
        <button type="button" className={tab === 'drafts' ? 'active' : ''} onClick={() => setTab('drafts')}>Drafts</button>
      </div>

      <Link to="/trips/plan" className="primary-btn" style={{ display: 'block', textAlign: 'center', textDecoration: 'none' }}>
        Plan a trip
      </Link>

      <div className="app-stack">
        {(list || []).map((t) => (
          <Link
            key={t.id}
            to={tab === 'drafts' ? `/trips/drafts/${t.id}/edit` : `/trips/${t.id}`}
            className="app-list-card"
          >
            <strong>{t.tripName || t.destination}</strong>
            <span className="app-muted">{t.startDate} → {t.endDate}</span>
          </Link>
        ))}
        {!list?.length && <p className="app-muted">No trips yet.</p>}
      </div>
    </PageFrame>
  );
}
