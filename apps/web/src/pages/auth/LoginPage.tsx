import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../../context/AuthProvider';
import { isDummyDataEnabled } from '../../config/dummyMode';
import { AuthLayout, CyberButton, CyberInput } from '../../components/cyber';

export default function LoginPage() {
  const { login, loggedIn } = useAuth();
  const nav = useNavigate();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [err, setErr] = useState('');
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (isDummyDataEnabled && loggedIn) {
      nav('/home', { replace: true });
    }
  }, [loggedIn, nav]);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setErr('');
    try {
      await login(email, password);
      nav('/home');
    } catch {
      setErr('LOGIN FAILED — CHECK CREDENTIALS');
    } finally {
      setLoading(false);
    }
  };

  return (
    <AuthLayout
      title="Breathe"
      titleDataText="BREATHE"
      subtitle="Establish uplink to air quality network..."
      terminalTitle="AUTH://LOGIN_GATE"
      terminalLines={[
        'initializing secure handshake...',
        'awaiting operator credentials',
        'channel: breathe/v1/encrypted',
      ]}
      terminalStatus="STATUS: AWAITING INPUT"
      badges={
        isDummyDataEnabled ? (
          <div className="auth-layout__badges">
            <span className="auth-layout__badge auth-layout__badge--warn">Dummy data mode</span>
          </div>
        ) : undefined
      }
    >
      <div className="auth-layout__panel animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer">
          <h2 className="cyber-card-title">Sign In</h2>
          <form className="auth-layout__form" onSubmit={submit}>
            <CyberInput
              label="Email"
              type="email"
              name="email"
              placeholder="operator@domain.net"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              autoComplete="email"
              required
            />
            <CyberInput
              label="Password"
              type="password"
              name="password"
              placeholder="••••••••"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              autoComplete="current-password"
              required
            />
            {err && <p className="auth-layout__err" role="alert">{err}</p>}
            <div className="auth-layout__actions">
              <CyberButton type="submit" variant="primary" disabled={loading}>
                {loading ? 'Signing in…' : 'Sign in'}
              </CyberButton>
            </div>
          </form>
        </div>
      </div>

      <div className="auth-layout__link-row">
        <span className="cyber-icon-diamond" aria-hidden="true"><span>◈</span></span>
        <Link className="auth-layout__link" to="/forgot-password">Forgot password</Link>
        <span className="cyber-icon-diamond" aria-hidden="true"><span>◈</span></span>
        <Link className="auth-layout__link" to="/register">Create account</Link>
      </div>
    </AuthLayout>
  );
}
