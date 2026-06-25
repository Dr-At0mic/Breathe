import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { tripsApi } from '../../api/trips';
import { TripRouteMap } from '../../components/TripRouteMap';
import { CyberButton, PageFrame } from '../../components/cyber';

export default function TripDetailsPage() {
  const { id } = useParams<{ id: string }>();
  const nav = useNavigate();
  const { data, isLoading } = useQuery({
    queryKey: ['trip', id],
    queryFn: () => tripsApi.get(id!),
    enabled: !!id,
  });
  const { data: route, error: routeError } = useQuery({
    queryKey: ['trip-route', id],
    queryFn: () => tripsApi.drivingRoute(id!),
    enabled: !!id,
    retry: false,
  });
  const complete = useMutation({
    mutationFn: () => tripsApi.complete(id!),
    onSuccess: () => nav('/profile'),
  });

  if (isLoading || !data) return <p className="app-loading">Loading trip…</p>;

  const insight = data.airWindowInsight as { summary?: string; peakAqi?: number } | undefined;
  const guidance = data.guidance as { headline?: string; tips?: string[] } | undefined;

  return (
    <PageFrame
      title={data.tripName || data.destination}
      titleDataText="TRIP"
      subtitle={`${data.originLabel || 'Start'} → ${data.destination}`}
    >
      <p className="app-muted">{data.startDate} — {data.endDate} · {data.transportMode}</p>

      <section className="cyber-card cyber-chamfer">
        <h3 className="app-section-title">Driving route</h3>
        {routeError ? (
          <p className="app-muted">Route not available. Set a primary saved location or trip origin.</p>
        ) : (
          <TripRouteMap route={route as Parameters<typeof TripRouteMap>[0]['route']} />
        )}
      </section>

      {insight && (
        <section className="cyber-card cyber-chamfer">
          <h3 className="app-section-title">Air window insight</h3>
          <p>{insight.summary || 'Forecast window for your travel dates.'}</p>
          {insight.peakAqi != null && <p className="app-muted">Peak AQI ~{insight.peakAqi}</p>}
        </section>
      )}

      {guidance && (
        <section className="cyber-card cyber-chamfer">
          <h3 className="app-section-title">Guidance</h3>
          <p>{guidance.headline}</p>
          <ul>{(guidance.tips || []).map((t) => <li key={t}>{t}</li>)}</ul>
        </section>
      )}

      <CyberButton
        type="button"
        variant="signal"
        onClick={() => { if (window.confirm('Mark this trip complete?')) complete.mutate(); }}
        disabled={complete.isPending}
      >
        Mark trip complete
      </CyberButton>
    </PageFrame>
  );
}
