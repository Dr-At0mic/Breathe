import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import AdminLayout from '../components/AdminLayout';
import { adminApi } from '../api';
import '../pages/dashboard.css';

export default function MlOpsPage() {
  const qc = useQueryClient();
  const drift = useQuery({ queryKey: ['drift-latest'], queryFn: adminApi.driftLatest });
  const history = useQuery({ queryKey: ['drift-history'], queryFn: () => adminApi.driftHistory(30) });
  const versions = useQuery({ queryKey: ['model-versions'], queryFn: adminApi.modelVersions });

  const capture = useMutation({
    mutationFn: adminApi.captureDrift,
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['drift-latest'] });
      qc.invalidateQueries({ queryKey: ['drift-history'] });
    },
  });

  const register = useMutation({
    mutationFn: adminApi.registerModelVersion,
    onSuccess: () => qc.invalidateQueries({ queryKey: ['model-versions'] }),
  });

  return (
    <AdminLayout>
      <section className="panel">
        <h2>Latest drift snapshot</h2>
        <button type="button" onClick={() => capture.mutate()} disabled={capture.isPending}>
          {capture.isPending ? 'Capturing…' : 'Capture now'}
        </button>
        <pre className="json-block">{JSON.stringify(drift.data, null, 2)}</pre>
      </section>

      <section className="panel">
        <h2>Drift history</h2>
        <table className="acc-table">
          <thead>
            <tr>
              <th>Captured</th>
              <th>Status</th>
              <th>PM2.5 R²</th>
              <th>PM10 R²</th>
              <th>NO2 R²</th>
            </tr>
          </thead>
          <tbody>
            {(history.data || []).map((row: {
              id: string;
              capturedAt: string;
              status: string;
              overallMae?: number;
              pm25R2?: number;
              pm10R2?: number;
              no2R2?: number;
            }) => (
              <tr key={row.id}>
                <td>{new Date(row.capturedAt).toLocaleString()}</td>
                <td>{row.status}</td>
                <td>{row.pm25R2?.toFixed(3) ?? '—'}</td>
                <td>{row.pm10R2?.toFixed(3) ?? '—'}</td>
                <td>{row.no2R2?.toFixed(3) ?? '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>

      <section className="panel">
        <h2>Model versions</h2>
        <button
          type="button"
          onClick={() => register.mutate({
            version: `manual-${new Date().toISOString().slice(0, 10)}`,
            parityOk: true,
            notes: 'Registered from admin UI',
          })}
          disabled={register.isPending}
        >
          Register current version
        </button>
        <table className="acc-table">
          <thead>
            <tr>
              <th>Version</th>
              <th>Parity OK</th>
              <th>Registered</th>
              <th>Notes</th>
            </tr>
          </thead>
          <tbody>
            {(versions.data || []).map((v: {
              id: string;
              version: string;
              parityOk?: boolean;
              deployedAt: string;
              notes?: string;
            }) => (
              <tr key={v.id}>
                <td>{v.version}</td>
                <td>{v.parityOk ? 'yes' : 'no'}</td>
                <td>{new Date(v.deployedAt).toLocaleString()}</td>
                <td>{v.notes || '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>
    </AdminLayout>
  );
}
