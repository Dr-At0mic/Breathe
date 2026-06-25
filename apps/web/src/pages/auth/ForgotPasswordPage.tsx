import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { authApi } from '../../api/auth';
import { AuthLayout, CyberButton, CyberInput } from '../../components/cyber';

export default function ForgotPasswordPage() {
  const nav = useNavigate();
  const [step, setStep] = useState<'email' | 'reset' | 'done'>('email');
  const [email, setEmail] = useState('');
  const [otp, setOtp] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [err, setErr] = useState('');
  const [loading, setLoading] = useState(false);

  const requestOtp = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setErr('');
    try {
      await authApi.requestPasswordReset(email);
      setStep('reset');
    } catch {
      setErr('Could not send reset code. Check the email and try again.');
    } finally {
      setLoading(false);
    }
  };

  const resetPassword = async (e: React.FormEvent) => {
    e.preventDefault();
    if (newPassword !== confirmPassword) {
      setErr('Passwords do not match.');
      return;
    }
    if (newPassword.length < 8) {
      setErr('Password must be at least 8 characters.');
      return;
    }
    setLoading(true);
    setErr('');
    try {
      await authApi.verifyPasswordReset(email, otp, newPassword);
      setStep('done');
    } catch {
      setErr('Invalid or expired code. Request a new one and try again.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <AuthLayout
      title="Reset"
      titleDataText="RESET"
      subtitle="Recover access to your air quality uplink..."
      terminalTitle="AUTH://PASSWORD_RECOVERY"
      terminalLines={[
        'Request one-time reset token via email channel.',
        'Token expires after verification window.',
      ]}
      footer={
        step !== 'done' ? (
          <Link className="auth-layout__link" to="/login">← Back to login</Link>
        ) : undefined
      }
    >
      <div className="auth-layout__panel animated-border cyber-chamfer">
        <div className="cyber-card cyber-chamfer">
          {step === 'email' && (
            <form className="auth-layout__form" onSubmit={requestOtp}>
              <h2 className="cyber-card-title">Send reset code</h2>
              <CyberInput
                type="email"
                label="Email"
                placeholder="operator@domain.net"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
              />
              {err && <p className="auth-layout__err" role="alert">{err}</p>}
              <div className="auth-layout__actions">
                <CyberButton type="submit" variant="primary" disabled={loading}>
                  {loading ? 'Sending…' : 'Send reset code'}
                </CyberButton>
              </div>
            </form>
          )}

          {step === 'reset' && (
            <form className="auth-layout__form" onSubmit={resetPassword}>
              <h2 className="cyber-card-title">New password</h2>
              <p className="auth-layout__step">Code sent to <strong>{email}</strong></p>
              <CyberInput
                label="Reset code"
                placeholder="000000"
                value={otp}
                onChange={(e) => setOtp(e.target.value)}
                required
              />
              <CyberInput
                type="password"
                label="New password"
                placeholder="••••••••"
                value={newPassword}
                onChange={(e) => setNewPassword(e.target.value)}
                required
                minLength={8}
              />
              <CyberInput
                type="password"
                label="Confirm password"
                placeholder="••••••••"
                value={confirmPassword}
                onChange={(e) => setConfirmPassword(e.target.value)}
                required
                minLength={8}
              />
              {err && <p className="auth-layout__err" role="alert">{err}</p>}
              <div className="auth-layout__actions">
                <CyberButton type="submit" variant="primary" disabled={loading}>
                  {loading ? 'Updating…' : 'Update password'}
                </CyberButton>
                <CyberButton
                  type="button"
                  variant="ghost"
                  onClick={() => { setStep('email'); setErr(''); }}
                >
                  Use a different email
                </CyberButton>
              </div>
            </form>
          )}

          {step === 'done' && (
            <div className="auth-layout__form">
              <h2 className="cyber-card-title">Password updated</h2>
              <p className="auth-layout__step">Your password has been updated.</p>
              <div className="auth-layout__actions">
                <CyberButton type="button" variant="signal" onClick={() => nav('/login')}>
                  Sign in
                </CyberButton>
              </div>
            </div>
          )}
        </div>
      </div>
    </AuthLayout>
  );
}
