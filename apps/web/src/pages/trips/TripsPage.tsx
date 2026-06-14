import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';

export default function TripsPage() {
  const [tab, setTab] = useState<'upcoming' | 'drafts'>('upcoming');
  const upcoming = useQuery({ queryKey: ['trips-upcoming'], queryFn: () => tripsApi.listUpcoming() });
  const drafts = useQuery({ queryKey: ['trips-drafts'], queryFn: () => tripsApi.listDrafts() });
  const list = tab === 'upcoming' ? upcoming.data : drafts.data;

  return (
    <div className="stack">
      <div className="tabs">
        <button type="button" className={tab === 'upcoming' ? 'active' : ''} onClick={() => setTab('upcoming')}>Upcoming</button>
        <button type="button" className={tab === 'drafts' ? 'active' : ''} onClick={() => setTab('drafts')}>Drafts</button>
      </div>
      <Link to="/trips/plan" className="primary-btn">Plan a trip</Link>
      {(list || []).map((t) => (
        <Link key={t.id} to={tab === 'drafts' ? `/trips/drafts/${t.id}/edit` : `/trips/${t.id}`} className="card trip-card">
          <strong>{t.tripName || t.destination}</strong>
          <span>{t.startDate} → {t.endDate}</span>
        </Link>
      ))}
      {!list?.length && <p className="muted">No trips yet.</p>}
    </div>
  );
}
