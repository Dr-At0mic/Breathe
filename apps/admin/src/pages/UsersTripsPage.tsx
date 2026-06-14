import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import AdminLayout from '../components/AdminLayout';
import { adminApi } from '../api';
import '../pages/dashboard.css';

export default function UsersTripsPage() {
  const [tripStatus, setTripStatus] = useState<string>('');
  const users = useQuery({ queryKey: ['admin-users'], queryFn: () => adminApi.users(100) });
  const trips = useQuery({
    queryKey: ['admin-trips', tripStatus],
    queryFn: () => adminApi.trips(100, tripStatus || undefined),
  });

  return (
    <AdminLayout>
      <section className="panel">
        <h2>Users ({users.data?.total ?? 0})</h2>
        <table className="acc-table">
          <thead>
            <tr>
              <th>Email</th>
              <th>Name</th>
              <th>Role</th>
              <th>Verified</th>
              <th>Joined</th>
            </tr>
          </thead>
          <tbody>
            {(users.data?.items || []).map((u: {
              id: string;
              email: string;
              displayName: string;
              role: string;
              emailVerified: boolean;
              createdAt: string;
            }) => (
              <tr key={u.id}>
                <td>{u.email}</td>
                <td>{u.displayName}</td>
                <td>{u.role}</td>
                <td>{u.emailVerified ? 'yes' : 'no'}</td>
                <td>{new Date(u.createdAt).toLocaleDateString()}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>

      <section className="panel">
        <h2>Trips ({trips.data?.total ?? 0})</h2>
        <label>
          Status filter{' '}
          <select value={tripStatus} onChange={(e) => setTripStatus(e.target.value)}>
            <option value="">All</option>
            <option value="upcoming">Upcoming</option>
            <option value="draft">Draft</option>
            <option value="completed">Completed</option>
          </select>
        </label>
        <table className="acc-table">
          <thead>
            <tr>
              <th>Trip</th>
              <th>Destination</th>
              <th>Status</th>
              <th>User</th>
              <th>Dates</th>
            </tr>
          </thead>
          <tbody>
            {(trips.data?.items || []).map((t: {
              id: string;
              tripName: string;
              destination: string;
              status: string;
              userEmail?: string;
              startDate?: string;
              endDate?: string;
            }) => (
              <tr key={t.id}>
                <td>{t.tripName}</td>
                <td>{t.destination}</td>
                <td>{t.status}</td>
                <td>{t.userEmail || '—'}</td>
                <td>{[t.startDate, t.endDate].filter(Boolean).join(' → ') || '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>
    </AdminLayout>
  );
}
