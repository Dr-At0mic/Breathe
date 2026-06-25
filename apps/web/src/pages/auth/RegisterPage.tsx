import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { authApi } from '../../api/auth';
import { useAuth } from '../../context/AuthProvider';
import { isDummyDataEnabled } from '../../config/dummyMode';
import { AuthLayout, CyberButton, CyberInput } from '../../components/cyber';

export default function RegisterPage() {
  const { login, loggedIn } = useAuth();
  const nav = useNavigate();
  const [step, setStep] = useState<'form' | 'otp'>('form');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [otp, setOtp] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (isDummyDataEnabled && loggedIn) {
      nav('/home', { replace: true });
    }
  }, [loggedIn, nav]);

  const requestOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isDummyDataEnabled) {
      setErr('');
      setStep('otp');
      return;
    }
    try {
      await authApi.requestOtp(email, password, displayName);
      setStep('otp');
    } catch {
      setErr('COULD NOT SEND OTP — RETRY');
    }
  };

  const verify = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isDummyDataEnabled) {
      await login(email, password);
      nav('/home');
      return;
    }
    try {
      await authApi.verifyOtp(email, otp);
      nav('/home');
    } catch {
      setErr('INVALID OTP — ACCESS DENIED');
    }
  };

  const isOtpStep = step === 'otp';

  return (
    <AuthLayout
      title="Register"
      titleDataText="REGISTER"
      subtitle={isOtpStep ? 'Verify transmission code from secure channel...' : 'Initialize new operator profile in the grid...'}
      terminalTitle={isOtpStep ? 'AUTH://OTP_VERIFY' : 'AUTH://NEW_OPERATOR'}
      terminalLines={
        isOtpStep
          ? [
              `target: ${email || 'unknown'}`,
              'otp channel open — enter 6-digit key',
              'session expires in 10:00',
            ]
          : [
              'creating operator credentials...',
              'display name + email required',
              'otp will be dispatched on submit',
            ]
      }
      terminalStatus={isOtpStep ? 'STATUS: AWAITING OTP' : 'STATUS: REGISTRATION MODE'}
      badges={
        isDummyDataEnabled ? (
          <div className="auth-layout__badges">
            <span className="auth-layout__badge auth-layout__badge--warn">Dummy data mode</span>
            <span className="auth-layout__badge">No API</span>
          </div>
        ) : undefined
      }
    >
      <p className="auth-layout__step">
        Phase <strong>{isOtpStep ? '02' : '01'}</strong> / 02
      </p>

      <div className="auth-layout__panel animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer">
          <h2 className="cyber-card-title">
            {isOtpStep ? 'Verify OTP' : 'Create Account'}
          </h2>

          {isOtpStep ? (
            <form className="auth-layout__form" onSubmit={verify}>
              <CyberInput
                label="OTP Code"
                name="otp"
                placeholder="000000"
                inputMode="numeric"
                autoComplete="one-time-code"
                value={otp}
                onChange={(e) => setOtp(e.target.value)}
                required
              />
              {err && <p className="auth-layout__err" role="alert">{err}</p>}
              <div className="auth-layout__actions">
                <CyberButton type="submit" variant="signal">
                  Verify &amp; sign in
                </CyberButton>
                <CyberButton
                  type="button"
                  variant="ghost"
                  onClick={() => { setStep('form'); setErr(''); }}
                >
                  Back to form
                </CyberButton>
              </div>
            </form>
          ) : (
            <form className="auth-layout__form" onSubmit={requestOtp}>
              <CyberInput
                label="Display Name"
                name="displayName"
                placeholder="Operator handle"
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                autoComplete="name"
                required
              />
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
                autoComplete="new-password"
                required
              />
              {err && <p className="auth-layout__err" role="alert">{err}</p>}
              <div className="auth-layout__actions">
                <CyberButton type="submit" variant="secondary">
                  Send OTP
                </CyberButton>
              </div>
            </form>
          )}
        </div>
      </div>

      <div className="auth-layout__link-row">
        <span className="cyber-icon-diamond" aria-hidden="true"><span>◈</span></span>
        <Link className="auth-layout__link" to="/login">Back to login</Link>
        <span className="cyber-icon-diamond" aria-hidden="true"><span>◈</span></span>
      </div>
    </AuthLayout>
  );
}
