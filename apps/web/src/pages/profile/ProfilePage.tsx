import { useRef } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { archiveApi, userApi } from '../../api/user';
import { useAuth } from '../../context/AuthProvider';
import { CyberButton, PageFrame } from '../../components/cyber';

function openCarbonExport(url: string) {
  if (url.startsWith('data:application/pdf')) {
    const a = document.createElement('a');
    a.href = url;
    a.download = 'breathe-carbon-report.pdf';
    a.click();
    return;
  }
  if (url.startsWith('http')) window.open(url, '_blank');
}

export default function ProfilePage() {
  const { user, refreshUser } = useAuth();
  const qc = useQueryClient();
  const fileRef = useRef<HTMLInputElement>(null);
  const summary = useQuery({ queryKey: ['archive-summary'], queryFn: () => archiveApi.summary() });
  const journeys = useQuery({ queryKey: ['archive-journeys'], queryFn: () => archiveApi.journeys() });
  const preservation = useQuery({ queryKey: ['preservation'], queryFn: () => archiveApi.preservation() });
  const notif = useQuery({ queryKey: ['notif-settings'], queryFn: () => userApi.getNotifications() });

  const exportCarbon = useMutation({
    mutationFn: () => archiveApi.exportCarbon(),
    onSuccess: (res) => {
      const url = (res as { downloadUrl?: string }).downloadUrl;
      if (url) openCarbonExport(url);
    },
  });

  const toggleNotif = useMutation({
    mutationFn: (enabled: boolean) => userApi.patchNotifications(enabled),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['notif-settings'] }),
  });

  const uploadAvatar = useMutation({
    mutationFn: (file: File) => userApi.uploadAvatar(file),
    onSuccess: () => refreshUser(),
  });

  return (
    <PageFrame title="Profile" titleDataText="PROFILE" subtitle="Operator settings, archive, and journey history">
      <section className="cyber-card cyber-chamfer profile-header" style={{ textAlign: 'center' }}>
        {user?.avatarUrl && <img src={user.avatarUrl} alt="" className="avatar" />}
        <h2 className="app-section-title" style={{ marginTop: '0.5rem' }}>{user?.displayName || user?.email}</h2>
        <p className="app-muted">{user?.email}</p>
        <input ref={fileRef} type="file" accept="image/*" hidden onChange={(e) => {
          const f = e.target.files?.[0];
          if (f) uploadAvatar.mutate(f);
        }} />
        <CyberButton type="button" variant="ghost" fullWidth={false} onClick={() => fileRef.current?.click()}>
          Change avatar
        </CyberButton>
      </section>

      <nav className="app-menu-grid">
        <Link to="/profile/health" className="app-menu-card">Health preferences</Link>
        <Link to="/profile/locations" className="app-menu-card">Saved locations</Link>
        <Link to="/notifications" className="app-menu-card">Notifications</Link>
        <Link to="/help" className="app-menu-card">Help & support</Link>
      </nav>

      <section className="cyber-card cyber-chamfer">
        <h3 className="app-section-title">In-app notifications</h3>
        <label className="toggle-row app-muted">
          <input
            type="checkbox"
            checked={(notif.data as { enabled?: boolean })?.enabled ?? true}
            onChange={(e) => toggleNotif.mutate(e.target.checked)}
          />
          Enabled (in-app inbox)
        </label>
      </section>

      <section className="cyber-card cyber-chamfer">
        <h3 className="app-section-title">Archive summary</h3>
        {summary.data ? (
          <p>
            {summary.data.totalDistanceKm} km · avg AQI {summary.data.avgAqiExposure}
            {(summary.data as { avgAqiLabel?: string }).avgAqiLabel && ` (${(summary.data as { avgAqiLabel?: string }).avgAqiLabel})`}
            {' '}· grade {summary.data.ecoGrade}
          </p>
        ) : <p className="app-muted">Loading…</p>}
      </section>

      <section className="cyber-card cyber-chamfer app-stack">
        <h3 className="app-section-title">Past journeys</h3>
        {(journeys.data?.journeys || []).map((j) => (
          <Link key={j.id} to={`/archive/${j.id}`} className="app-list-card">
            <strong>{(j as { tripTitle?: string }).tripTitle || j.title}</strong>
            <span className="app-muted">
              {(j as { dates?: string }).dates || j.date}
              {(j as { aqi?: number }).aqi != null && ` · AQI ${(j as { aqi?: number }).aqi}`}
            </span>
          </Link>
        ))}
        {!journeys.data?.journeys?.length && <p className="app-muted">No journeys archived yet.</p>}
      </section>

      <section className="cyber-card cyber-chamfer">
        <h3 className="app-section-title">Lifetime preservation</h3>
        {preservation.data ? (
          <>
            <p>{(preservation.data as { message?: string }).message}</p>
            <p className="app-muted">
              {(preservation.data as { co2AvoidedKg?: number }).co2AvoidedKg ?? 0} kg CO₂ avoided
              {' · '}
              {(preservation.data as { tripCount?: number }).tripCount ?? 0} trips
            </p>
          </>
        ) : <p className="app-muted">Loading…</p>}
        <CyberButton type="button" variant="secondary" onClick={() => exportCarbon.mutate()} disabled={exportCarbon.isPending}>
          Export carbon report
        </CyberButton>
      </section>
    </PageFrame>
  );
}
