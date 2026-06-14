import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { notificationsApi } from '../api/user';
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
    <div className="stack">
      <div className="row-between">
        <h2>Notifications</h2>
        {items.some((n) => !n.read) && (
          <button type="button" className="secondary-btn" onClick={() => markAll.mutate()} disabled={markAll.isPending}>
            Mark all read
          </button>
        )}
      </div>
      {isLoading && <p>Loading…</p>}
      {items.length === 0 && <p className="muted">No notifications yet.</p>}
      {items.map((n: NotificationItem) => (
        <article
          key={n.id}
          className={`card ${n.read ? '' : 'unread'}`}
          onClick={() => { if (!n.read) markOne.mutate(n.id); }}
          role="button"
          tabIndex={0}
        >
          <strong>{n.title}</strong>
          <p>{n.body}</p>
          <small>{new Date(n.createdAt).toLocaleString()}</small>
        </article>
      ))}
    </div>
  );
}
