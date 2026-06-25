import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { notificationsApi } from '../api/user';
import { CyberButton, PageFrame } from '../components/cyber';
import type { NotificationItem } from '../types';

export default function NotificationsPage() {
  const qc = useQueryClient();
  const { data, isLoading } = useQuery({
    queryKey: ['notifications'],
    queryFn: () => notificationsApi.list(),
  });

  const markAll = useMutation({
    mutationFn: () => notificationsApi.markAllRead(),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['notifications'] }),
  });

  const markOne = useMutation({
    mutationFn: (id: string) => notificationsApi.markRead(id),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['notifications'] }),
  });

  const items = data?.items || [];

  return (
    <PageFrame title="Alerts" titleDataText="ALERTS" subtitle="System notifications and air quality alerts">
      {items.some((n) => !n.read) && (
        <CyberButton type="button" variant="ghost" onClick={() => markAll.mutate()} disabled={markAll.isPending}>
          Mark all read
        </CyberButton>
      )}
      {isLoading && <p className="app-muted">Loading…</p>}
      {items.length === 0 && !isLoading && <p className="app-muted">No notifications yet.</p>}
      <div className="app-stack">
        {items.map((n: NotificationItem) => (
          <article
            key={n.id}
            className={`cyber-card cyber-chamfer app-list-card ${n.read ? '' : 'unread'}`}
            onClick={() => { if (!n.read) markOne.mutate(n.id); }}
            onKeyDown={(e) => { if (e.key === 'Enter' && !n.read) markOne.mutate(n.id); }}
            role="button"
            tabIndex={0}
          >
            <strong>{n.title}</strong>
            <p>{n.body}</p>
            <small className="app-muted">{new Date(n.createdAt).toLocaleString()}</small>
          </article>
        ))}
      </div>
    </PageFrame>
  );
}
